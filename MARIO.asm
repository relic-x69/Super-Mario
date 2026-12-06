[org 0x100]
; MARIO.ASM
; Build: nasm proj1.asm -f bin -o proj1.com -l proj1.lst
; Run:   proj1
; Controls: arrows move, Left Shift runs, Space jumps, P pauses, Esc returns.
; This listing groups repeated stack instructions and bitmap rows.
; Conditional jumps are expanded to long form by the macros below, so
; the 8086 short-jump range limit (+/-127 bytes) is no longer a problem.

cpu 8086
bits 16

; ---- Long conditional jumps for 8086 ----
; Each macro jumps over a near JMP using the inverted short condition.
%macro LJ 2
    db %1, 3
    jmp near %2
%endmacro

%macro jo   1
    LJ 71h,%1
%endmacro
%macro jno  1
    LJ 70h,%1
%endmacro
%macro jb   1
    LJ 73h,%1
%endmacro
%macro jc   1
    LJ 73h,%1
%endmacro
%macro jnae 1
    LJ 73h,%1
%endmacro
%macro jae  1
    LJ 72h,%1
%endmacro
%macro jnc  1
    LJ 72h,%1
%endmacro
%macro jnb  1
    LJ 72h,%1
%endmacro
%macro je   1
    LJ 75h,%1
%endmacro
%macro jz   1
    LJ 75h,%1
%endmacro
%macro jne  1
    LJ 74h,%1
%endmacro
%macro jnz  1
    LJ 74h,%1
%endmacro
%macro jbe  1
    LJ 77h,%1
%endmacro
%macro jna  1
    LJ 77h,%1
%endmacro
%macro ja   1
    LJ 76h,%1
%endmacro
%macro jnbe 1
    LJ 76h,%1
%endmacro
%macro js   1
    LJ 79h,%1
%endmacro
%macro jns  1
    LJ 78h,%1
%endmacro
%macro jl   1
    LJ 7Dh,%1
%endmacro
%macro jnge 1
    LJ 7Dh,%1
%endmacro
%macro jge  1
    LJ 7Ch,%1
%endmacro
%macro jnl  1
    LJ 7Ch,%1
%endmacro
%macro jle  1
    LJ 7Fh,%1
%endmacro
%macro jng  1
    LJ 7Fh,%1
%endmacro
%macro jg   1
    LJ 7Eh,%1
%endmacro
%macro jnle 1
    LJ 7Eh,%1
%endmacro
; ---- end of long jump block ----

jmp boot

; The 8086 can push a word from memory. K(x) names a stored argument.
%define K(x) word [arg_ %+ x]

%macro begin 0
    push bp
    mov bp,sp
    push ax
    push bx
    push cx
    push dx
    push si
    push di
%endmacro

%macro finish 1
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    pop bp
    ret %1
%endmacro

; Push arguments right to left so the first argument is at [bp+4].
%macro call1 2
    push %2
    call %1
%endmacro

%macro call2 3
    push %3
    push %2
    call %1
%endmacro

%macro call3 4
    push %4
    push %3
    push %2
    call %1
%endmacro

%macro call4 5
    push %5
    push %4
    push %3
    push %2
    call %1
%endmacro

%macro call5 6
    push %6
    push %5
    push %4
    push %3
    push %2
    call %1
%endmacro

W        equ 320
H        equ 200
COLS     equ 64
WORLD    equ COLS*16
POLE     equ 59*16
FPS      equ 30
DIVISOR  equ 39773

LEFT     equ 4bh
RIGHT    equ 4dh
SPACE    equ 39h
SHIFTKEY equ 2ah
ENTERKEY equ 1ch
ESCAPE   equ 01h
PAUSEKEY equ 19h

; Each position contains a fraction byte and a whole-pixel word.
FX     equ 0
X      equ 1
FY     equ 3
Y      equ 4
VX     equ 6
VY     equ 8
KIND   equ 10
AGE    equ 11
HT     equ 12
LIVE   equ 13
SIZEOF equ 14

GOOM   equ 1
KOOP   equ 2
FLAT   equ 3
STILL  equ 4
SLIDE  equ 5
SHROOM equ 6

TITLE  equ 0
PLAY   equ 1
PAUSED equ 2
DYING  equ 3
LOST   equ 4
WIN    equ 5
CLEAR  equ 6
OVER   equ 7
QUIT   equ 8

; boot -- DOS entry and main loop. No arguments or return. Owns all registers.
boot:
    cli
    mov ax,cs
    mov ss,ax
    mov sp,stackTop
    sti
    mov ds,ax
    mov es,ax
    cld

    ; Release unused DOS memory, then reserve 64000 bytes for the frame.
    mov bx,(stackTop-$$+100h+15)/16
    mov ah,4ah
    int 21h
    jc .failed
    mov bx,4000
    mov ah,48h
    int 21h
    jc .failed
    mov [buffer],ax

    ; Save the keyboard and timer vectors before replacing them.
    mov ax,3509h
    int 21h
    mov [oldKey],bx
    mov [oldKey+2],es
    mov ax,3508h
    int 21h
    mov [oldTick],bx
    mov [oldTick+2],es

    mov ax,13h
    int 10h
    mov dx,keyIRQ
    mov ax,2509h
    int 21h
    mov dx,tickIRQ
    mov ax,2508h
    int 21h

    ; Program PIT channel zero for approximately 30 ticks per second.
    cli
    mov al,36h
    out 43h,al
    mov ax,DIVISOR
    out 40h,al
    mov al,ah
    out 40h,al
    sti
    mov es,[buffer]

.wait:
    cli
    cmp word [pending],0
    jne .frame
    sti
    hlt
    jmp .wait

.frame:
    dec word [pending]

    ; Snapshot both key tables while IRQ1 cannot change them.
    push es
    push ds
    pop es
    mov si,held
    mov di,keys
    mov cx,128
    rep movsw
    xor ax,ax
    mov di,pressed
    mov cx,64
    rep stosw
    pop es
    sti

    mov bx,[state]
    shl bx,1
    call word [states+bx]
    cmp word [state],QUIT
    je .exit

    ; If rendering ran long, catch up on physics before drawing again.
    cmp word [pending],0
    jne .wait
    call render
    jmp .wait

.exit:
    cli
    mov al,36h
    out 43h,al
    xor al,al
    out 40h,al
    out 40h,al

    ; DOS takes each replacement vector in DS:DX.
    push ds
    lds dx,[oldTick]
    mov ax,2508h
    int 21h
    pop ds
    lds dx,[oldKey]
    mov ax,2509h
    int 21h
    push cs
    pop ds
    sti

    mov es,[buffer]
    mov ah,49h
    int 21h
    mov ax,3
    int 10h
    mov ax,4c00h
    int 21h

.failed:
    ; Allocation failures occur before the interrupt handlers are installed.
    mov ax,3
    int 10h
    mov ax,4c01h
    int 21h

; keyIRQ -- IRQ1 scan code -> held and pressed tables. Preserves registers.
keyIRQ:
    push ax
    push bx
    in al,60h
    cmp al,0e0h
    jae .ack
    xor bx,bx
    mov bl,al
    and bl,7fh
    test al,80h
    jnz .up

    ; Repeated make codes do not create a second jump or menu press.
    cmp byte [cs:held+bx],0
    jne .ack
    mov byte [cs:held+bx],1
    mov byte [cs:pressed+bx],1
    cmp bl,LEFT
    je .dir
    cmp bl,RIGHT
    jne .ack
.dir:
    mov [cs:lastKey],bl
    jmp .ack
.up:
    mov byte [cs:held+bx],0
.ack:
    in al,61h
    mov ah,al
    or al,80h
    out 61h,al
    mov al,ah
    out 61h,al
    mov al,20h
    out 20h,al
    pop bx
    pop ax
    iret

; tickIRQ -- IRQ0 -> pending game tick. Preserves registers and BIOS time.
tickIRQ:
    pushf
    inc word [cs:pending]
    add word [cs:biosPhase],DIVISOR
    jc .bios
    push ax
    mov al,20h
    out 20h,al
    pop ax
    popf
    iret
.bios:
    ; The BIOS handler acknowledges the interrupts forwarded to it.
    popf
    jmp far [cs:oldTick]

; resetLevel -- restore the map, actors, clock and hero. No args/clobbers.
resetLevel:
    begin
    push es
    push ds
    pop es
    mov si,original
    mov di,map
    mov cx,COLS*12
    rep movsb
    mov si,spawn
    mov di,hero
    mov cx,SIZEOF*9
    rep movsb
    mov di,lifeData
    mov cx,lifeEnd-lifeData
    xor ax,ax
    rep stosb
    pop es
    mov word [hp],1
    mov word [ground],1
    mov word [clock],300
    mov word [state],PLAY
    finish 0

; titleStep -- process title choices and start a new game. No args/clobbers.
titleStep:
    begin
    mov al,[edge+48h]
    or al,[edge+50h]
    jz .select
    xor word [menu],1
.select:
    cmp byte [edge+ESCAPE],0
    jne .quit
    cmp byte [edge+ENTERKEY],0
    je .end
    cmp word [menu],0
    jne .quit
    mov word [score],0
    mov word [score+2],0
    mov word [coins],0
    mov word [lives],3
    call resetLevel
    jmp .end
.quit:
    mov word [state],QUIT
.end:
    finish 0

; toTitle -- return to the title with START selected. No args/clobbers.
toTitle:
    begin
    mov word [state],TITLE
    mov word [menu],0
    finish 0

; pauseStep -- resume or leave the paused game. No args/clobbers.
pauseStep:
    begin
    cmp byte [edge+ESCAPE],0
    je .resume
    call toTitle
    jmp .end
.resume:
    cmp byte [edge+PAUSEKEY],0
    je .end
    mov word [state],PLAY
.end:
    finish 0

; endStep -- Enter leaves the result screen. No args/clobbers.
endStep:
    begin
    cmp byte [edge+ENTERKEY],0
    je .end
    call toTitle
.end:
    finish 0

; getTile(x,y) -- returns tile address in AX, or zero outside the world.
getTile:
    begin
    mov bx,[bp+4]
    mov ax,[bp+6]
    cmp bx,WORLD
    jae .outside
    cmp ax,192
    jae .outside
    mov cl,4
    shr bx,cl
    shr ax,cl
    mov cl,6
    shl ax,cl
    add ax,bx
    add ax,map
    jmp .end
.outside:
    xor ax,ax
.end:
    mov [bp-2],ax
    finish 4

; scan(x,y,w,h,code) -- AX = first matching tile address, or zero.
; Code zero requests any solid tile, numbered 1 through 10.
scan:
    begin
    mov dx,[bp+6]
    mov di,dx
    add di,[bp+10]
.row:
    mov bx,[bp+4]
    mov si,bx
    add si,[bp+8]
.col:
    call2 getTile,bx,dx
    or ax,ax
    jz .next
    push si
    mov si,ax
    mov cl,[si]
    pop si
    cmp word [bp+12],0
    jne .exact
    cmp cl,1
    jb .next
    cmp cl,10
    jbe .end
    jmp .next
.exact:
    cmp cl,[bp+12]
    je .end
.next:
    ; Visit each crossed tile boundary once.
    and bx,-16
    add bx,16
    cmp bx,si
    jl .col
    and dx,-16
    add dx,16
    cmp dx,di
    jl .row
    xor ax,ax
.end:
    mov [bp-2],ax
    finish 10

; addScore(points) -- add to the two-word score and cap at 999999. No clobbers.
addScore:
    begin
    mov ax,[bp+4]
    add [score],ax
    adc word [score+2],0
    cmp word [score+2],15
    jb .end
    ja .limit
    cmp word [score],423fh
    jbe .end
.limit:
    mov word [score+2],15
    mov word [score],423fh
.end:
    finish 2

; extraLife -- grant a life up to the maximum of 99. No args/clobbers.
extraLife:
    begin
    cmp word [lives],99
    jae .end
    inc word [lives]
.end:
    finish 0

; coin -- award one coin, its points and the hundredth-coin life. No clobbers.
coin:
    begin
    call1 addScore,K(200)
    inc word [coins]
    cmp word [coins],100
    jb .end
    mov word [coins],0
    call extraLife
.end:
    finish 0

; advance(position,velocity) -- add signed 8.8 velocity to 16.8 position.
; Updates the three position bytes and preserves general registers.
advance:
    begin
    mov si,[bp+4]
    mov ax,[bp+6]
    cwd
    add [si],ax
    adc [si+2],dl
    finish 4

; moveBody(record) -- resolve horizontal then vertical tile contact. No clobbers.
moveBody:
    begin
    mov si,[bp+4]
    mov di,16
    xor cx,cx
    cmp si,hero
    jne .horizontal
    mov di,12
    mov cx,2
    mov word [ground],0
.horizontal:
    call2 advance,si,word [si+VX]
    mov bx,[si+X]
    add bx,cx
    cmp word [si+VX],0
    je .vertical
    jl .wall
    add bx,di
    dec bx
.wall:
    xor ax,ax
    mov al,[si+HT]
    call5 scan,bx,word [si+Y],K(1),ax,K(0)
    or ax,ax
    jz .vertical

    ; Flush the leading hitbox edge against the solid tile.
    and bx,-16
    cmp word [si+VX],0
    jl .left
    sub bx,di
    jmp .snapX
.left:
    add bx,16
.snapX:
    sub bx,cx
    mov [si+X],bx
    mov byte [si+FX],0
    cmp si,hero
    jne .turn
    mov word [si+VX],0
    jmp .vertical
.turn:
    neg word [si+VX]
.vertical:
    mov ax,[si+VY]
    add ax,64
    cmp ax,1024
    jle .fall
    mov ax,1024
.fall:
    mov [si+VY],ax
    lea bx,[si+FY]
    call2 advance,bx,ax
    mov dx,[si+Y]
    xor bx,bx
    mov bl,[si+HT]
    test ax,8000h
    jnz .probe
    add dx,bx
.probe:
    mov ax,[si+X]
    add ax,cx
    call5 scan,ax,dx,di,K(1),K(0)
    or ax,ax
    jz .end
    cmp word [si+VY],0
    jl .ceiling

    ; Exact contact at the feet counts as standing.
    and dx,-16
    sub dx,bx
    cmp si,hero
    jne .snapY
    mov word [ground],1
    mov word [chain],0
    jmp .snapY
.ceiling:
    cmp si,hero
    jne .below
    mov ax,[si+X]
    add ax,8
    call2 getTile,ax,dx
    mov [headHit],ax
.below:
    and dx,-16
    add dx,16
.snapY:
    mov [si+Y],dx
    mov byte [si+FY],0
    mov word [si+VY],0
.end:
    finish 2

; player -- apply acceleration, buffered jumping and world limits. No clobbers.
player:
    begin
    mov ax,[hero+Y]
    xor bx,bx
    mov bl,[hero+HT]
    add ax,bx
    mov [prevFeet],ax
    mov word [headHit],0

    ; Walk at up to 2 pixels/tick, or run at up to 3.
    mov ax,[hero+VX]
    mov bx,512
    cmp byte [keys+SHIFTKEY],0
    je .dir
    mov bx,768
.dir:
    mov cl,[keys+RIGHT]
    mov ch,[keys+LEFT]
    or cx,cx
    jz .friction
    cmp cl,ch
    jne .single
    cmp byte [lastKey],RIGHT
    je .right
    jmp .left
.single:
    or cl,cl
    jnz .right
.left:
    mov word [mirror],1
    sub ax,48
    neg bx
    cmp ax,bx
    jge .speed
    jmp .limit
.right:
    mov word [mirror],0
    add ax,48
    cmp ax,bx
    jle .speed
.limit:
    mov ax,bx
    jmp .speed
.friction:
    or ax,ax
    js .negative
    sub ax,32
    jns .speed
    jmp .stop
.negative:
    add ax,32
    jle .speed
.stop:
    xor ax,ax
.speed:
    mov [hero+VX],ax

    ; Keep a new Space press for four ticks so a near-landing press works.
    cmp byte [edge+SPACE],0
    je .tryJump
    mov byte [jumpLeft],4
.tryJump:
    cmp byte [jumpLeft],0
    je .cut
    dec byte [jumpLeft]
    cmp word [ground],0
    je .cut
    mov byte [jumpLeft],0
    mov word [hero+VY],-1440
    jmp .move

.cut:
    ; A quick tap gets one full takeoff step before the release cuts the jump.
    cmp byte [keys+SPACE],0
    jne .move
    cmp word [hero+VY],-800
    jge .move
    mov word [hero+VY],-800
.move:
    call1 moveBody,K(hero)
    mov ax,[camera]
    cmp [hero+X],ax
    jl .clamp
    mov ax,WORLD-16
    cmp [hero+X],ax
    jle .end
.clamp:
    mov [hero+X],ax
    mov byte [hero+FX],0
    mov word [hero+VX],0
.end:
    finish 0

; overlap(first,second) -- AX = 1 for overlapping hitboxes, otherwise 0.
overlap:
    begin
    mov si,[bp+4]
    mov di,[bp+6]
    mov bx,[si+X]
    mov cx,16
    cmp si,hero
    jne .x
    add bx,2
    mov cx,12
.x:
    mov dx,[di+X]
    add dx,16
    cmp bx,dx
    jge .miss
    add bx,cx
    cmp bx,[di+X]
    jle .miss
    xor ax,ax
    mov al,[di+HT]
    add ax,[di+Y]
    cmp [si+Y],ax
    jge .miss
    xor ax,ax
    mov al,[si+HT]
    add ax,[si+Y]
    cmp ax,[di+Y]
    jle .miss
    mov ax,1
    jmp .end
.miss:
    xor ax,ax
.end:
    mov [bp-2],ax
    finish 4

; actors -- move, turn, activate and expire enemies and items. No clobbers.
actors:
    begin
    mov si,enemies
.loop:
    cmp byte [si+KIND],0
    je .next
    mov bx,[si+X]
    sub bx,[camera]
    cmp bx,-32
    jl .remove
    cmp bx,336
    jg .checkActive
    mov byte [si+LIVE],1
.checkActive:
    cmp byte [si+LIVE],0
    je .next
    cmp byte [si+AGE],0
    je .walk
    dec byte [si+AGE]
    cmp byte [si+KIND],FLAT
    jne .walk
    cmp byte [si+AGE],0
    je .remove
    jmp .next
.walk:
    cmp byte [si+KIND],KOOP
    jne .move

    ; A grounded Koopa turns before its leading foot goes over a ledge.
    cmp word [si+VY],0
    jne .move
    mov dx,[si+Y]
    add dx,16
    call5 scan,word [si+X],dx,K(16),K(1),K(0)
    or ax,ax
    jz .move
    mov bx,[si+X]
    dec bx
    cmp word [si+VX],0
    jl .ledge
    add bx,17
.ledge:
    call5 scan,bx,dx,K(1),K(1),K(0)
    or ax,ax
    jnz .move
    neg word [si+VX]
.move:
    call1 moveBody,si
    cmp word [si+Y],192
    jl .next
.remove:
    mov byte [si+KIND],0
.next:
    add si,SIZEOF
    cmp si,actorsEnd
    jb .loop

    ; Test each enemy pair once.
    mov si,enemies
.outer:
    lea di,[si+SIZEOF]
.inner:
    cmp di,items
    jae .outerNext
    cmp byte [si+LIVE],0
    je .outerNext
    cmp byte [di+LIVE],0
    je .pairNext
    mov al,[si+KIND]
    mov ah,[di+KIND]
    or al,al
    jz .outerNext
    or ah,ah
    jz .pairNext
    cmp al,FLAT
    je .outerNext
    cmp ah,FLAT
    je .pairNext
    call2 overlap,si,di
    or ax,ax
    jz .pairNext
    cmp byte [si+KIND],SLIDE
    je .killRight
    cmp byte [di+KIND],SLIDE
    jne .walkers
    mov byte [si+KIND],0
    jmp .award
.killRight:
    mov byte [di+KIND],0
.award:
    call1 addScore,K(500)
    jmp .pairNext
.walkers:
    mov bx,si
    mov cx,di
    mov ax,[si+X]
    cmp ax,[di+X]
    jle .ordered
    xchg bx,cx
.ordered:
    cmp word [bx+VX],0
    jle .other
    neg word [bx+VX]
.other:
    mov bx,cx
    cmp word [bx+VX],0
    jge .pairNext
    neg word [bx+VX]
.pairNext:
    add di,SIZEOF
    jmp .inner
.outerNext:
    add si,SIZEOF
    cmp si,items
    jb .outer
    finish 0

; contacts -- resolve Mario against active enemies and mushrooms. No clobbers.
contacts:
    begin
    mov si,enemies
.loop:
    cmp byte [si+LIVE],0
    je .next
    cmp byte [si+KIND],0
    je .next
    cmp byte [si+KIND],FLAT
    je .next
    call2 overlap,K(hero),si
    or ax,ax
    jz .next
    cmp byte [si+KIND],SHROOM
    je .grow
    cmp byte [si+AGE],0
    jne .next
    cmp byte [si+KIND],STILL
    je .kick

    ; Stomping requires downward movement and a previous foot position above
    ; the enemy's midpoint.
    cmp word [hero+VY],0
    jle .hurt
    mov ax,[si+Y]
    add ax,8
    cmp [prevFeet],ax
    jg .hurt

    mov ax,[si+Y]
    xor bx,bx
    mov bl,[hero+HT]
    sub ax,bx
    mov [hero+Y],ax
    mov byte [hero+FY],0
    mov word [ground],0
    mov word [hero+VY],-768
    cmp byte [keys+SPACE],0
    je .stomp
    mov word [hero+VY],-1152
.stomp:
    mov word [si+VX],0
    cmp byte [si+KIND],GOOM
    jne .shell
    mov byte [si+KIND],FLAT
    mov byte [si+AGE],FPS
    jmp .chain
.shell:
    mov byte [si+KIND],STILL
.chain:
    mov bx,[chain]
    cmp bx,10
    jae .life
    inc word [chain]
    shl bx,1
    call1 addScore,word [stompTable+bx]
    jmp .next
.life:
    call extraLife
    jmp .next
.hurt:
    cmp word [blink],0
    jne .next
    cmp word [hp],2
    jne .fatal
    mov word [hp],1
    mov byte [hero+HT],16
    add word [hero+Y],16
    mov word [blink],FPS*2+1
    jmp .next
.fatal:
    mov word [fatal],1
    jmp .end
.kick:
    mov byte [si+KIND],SLIDE
    mov byte [si+AGE],8
    mov word [si+VX],768
    mov ax,[hero+X]
    cmp ax,[si+X]
    jl .kickPoints
    jg .kickLeft
    cmp word [mirror],0
    je .kickPoints
.kickLeft:
    neg word [si+VX]
.kickPoints:
    call1 addScore,K(400)
    jmp .next
.grow:
    mov byte [si+KIND],0
    call1 addScore,K(1000)
    cmp word [hp],2
    je .next
    mov word [hp],2
    mov byte [hero+HT],32
    sub word [hero+Y],16
.next:
    add si,SIZEOF
    cmp si,actorsEnd
    jb .loop
.end:
    finish 0

; blocks -- handle head hits and collect overlapping map coins. No clobbers.
blocks:
    begin
    mov si,[headHit]
    or si,si
    jz .coins
    cmp byte [si],2
    jne .question
    cmp word [hp],2
    jne .coins
    mov byte [si],0
    call1 addScore,K(50)
    jmp .coins
.question:
    cmp byte [si],3
    jne .power
    mov byte [si],5

    ; Recover the block's world position for the rising coin.
    mov ax,si
    sub ax,map
    mov bx,ax
    and bx,63
    mov cl,4
    shl bx,cl
    mov [popX],bx
    mov cl,6
    shr ax,cl
    mov cl,4
    shl ax,cl
    sub ax,16
    mov [popY],ax
    mov word [popAge],12
    call coin
    jmp .coins
.power:
    cmp byte [si],4
    jne .coins
    mov byte [si],5
    mov di,items
    cmp byte [di+KIND],0
    je .spawn
    add di,SIZEOF
.spawn:
    mov ax,si
    sub ax,map
    mov bx,ax
    and bx,COLS-1
    mov cl,4
    shl bx,cl
    mov [di+X],bx
    mov cl,6
    shr ax,cl
    dec ax
    mov cl,4
    shl ax,cl
    mov [di+Y],ax
    mov byte [di+FX],0
    mov byte [di+FY],0
    mov byte [di+KIND],SHROOM
    mov byte [di+LIVE],1
    mov word [di+VX],256
    mov word [di+VY],0
.coins:
    mov bx,[hero+X]
    add bx,2
    xor dx,dx
    mov dl,[hero+HT]
    call5 scan,bx,word [hero+Y],K(12),dx,K(11)
    or ax,ax
    jz .end
    mov si,ax
    mov byte [si],0
    call coin
    jmp .coins
.end:
    finish 0

; playStep -- process one game tick in frame-rule order. No args/clobbers.
playStep:
    begin
    cmp byte [edge+ESCAPE],0
    je .pause
    call toTitle
    jmp .end
.pause:
    cmp byte [edge+PAUSEKEY],0
    je .simulate
    mov word [state],PAUSED
    jmp .end
.simulate:
    inc word [phase]
    cmp word [popAge],0
    je .motion
    dec word [popAge]
.motion:
    call player
    call actors
    call contacts
    cmp word [fatal],0
    jne .timers
    call blocks
.timers:
    cmp word [blink],0
    je .second
    dec word [blink]
.second:
    inc word [subsec]
    cmp word [subsec],FPS
    jb .test
    mov word [subsec],0
    dec word [clock]
.test:
    cmp word [hero+Y],192
    jge .pit
    cmp word [clock],0
    je .die
    cmp word [fatal],0
    jne .die

    ; Flag points depend on the map row containing Mario's feet.
    mov bx,[hero+X]
    add bx,2
    xor dx,dx
    mov dl,[hero+HT]
    call5 scan,bx,word [hero+Y],K(12),dx,K(12)
    or ax,ax
    jz .camera
    add dx,[hero+Y]
    dec dx
    mov cl,4
    shr dx,cl
    cmp dx,8
    jbe .zone
    mov dx,8
.zone:
    mov bx,dx
    shl bx,1
    call1 addScore,word [flagTable+bx]
    mov word [hero+X],POLE
    mov ax,[hero+Y]
    mov [slideY],ax
    mov word [state],WIN
    mov word [age],0
    jmp .camera
.die:
    mov word [hero+VY],-1254
.pit:
    mov word [state],DYING
    mov word [age],0
    mov word [ground],0
    mov word [blink],0
.camera:
    mov ax,[hero+X]
    sub ax,160
    cmp ax,[camera]
    jle .end
    cmp ax,WORLD-W
    jle .follow
    mov ax,WORLD-W
.follow:
    mov [camera],ax
.end:
    finish 0

; deathStep -- animate the fall and deduct one life. No args/clobbers.
deathStep:
    begin
    add word [hero+VY],64
    call2 advance,K(hero_FY),word [hero+VY]
    inc word [age]
    cmp word [age],45
    jb .end
    cmp word [hero+Y],200
    jl .end
    mov word [age],0
    mov word [state],LOST
    dec word [lives]
    jnz .end
    mov word [state],OVER
.end:
    finish 0

; lostStep -- wait two seconds before restoring the level. No args/clobbers.
lostStep:
    begin
    inc word [age]
    cmp word [age],60
    jb .end
    call resetLevel
.end:
    finish 0

; winStep -- slide, walk and credit the frozen time once. No args/clobbers.
winStep:
    begin
    inc word [age]
    mov bx,[age]
    cmp bx,FPS
    ja .walk
    mov ax,144
    xor dx,dx
    mov dl,[hero+HT]
    sub ax,dx
    sub ax,[slideY]
    imul bx
    mov bx,FPS
    idiv bx
    add ax,[slideY]
    mov [hero+Y],ax
    jmp .end
.walk:
    inc word [hero+X]
    mov word [mirror],0
    mov word [ground],1
    mov word [hero+VX],256
    cmp bx,60
    jb .end
    mov ax,[clock]
    mov bx,50
    mul bx
    call1 addScore,ax
    mov word [state],CLEAR
.end:
    finish 0

; offsetXY(x,y) -- AX = y*320+x, using y*256+y*64.
offsetXY:
    begin
    mov bx,[bp+6]
    mov ax,bx
    mov cl,6
    shl bx,cl
    mov cl,8
    shl ax,cl
    add ax,bx
    add ax,[bp+4]
    mov [bp-2],ax
    finish 4

; fillRect(x,y,w,h,color) -- fill a clipped rectangle in ES. No clobbers.
fillRect:
    begin
    mov bx,[bp+4]
    mov dx,[bp+6]
    mov si,[bp+8]
    add si,bx
    mov di,[bp+10]
    add di,dx
    cmp bx,0
    jge .y
    xor bx,bx
.y:
    cmp dx,0
    jge .right
    xor dx,dx
.right:
    cmp si,W
    jle .bottom
    mov si,W
.bottom:
    cmp di,H
    jle .clip
    mov di,H
.clip:
    sub si,bx
    jle .end
    sub di,dx
    jle .end
    mov dx,di
    mov ax,[bp+6]
    cmp ax,0
    jge .start
    xor ax,ax
.start:
    call2 offsetXY,bx,ax
    mov di,ax
    mov ax,[bp+12]
.row:
    mov cx,si
    rep stosb
    add di,W
    sub di,si
    dec dx
    jnz .row
.end:
    finish 10

; putPixel(x,y,color) -- write one clipped pixel. No clobbers.
putPixel:
    begin
    call5 fillRect,word [bp+4],word [bp+6],K(1),K(1),word [bp+8]
    finish 6

; sprite(x,y,bitmap,mirror) -- draw clipped transparent sprite rows. No clobbers.
sprite:
    begin
    mov si,[bp+8]
    xor cx,cx
    lodsb
    mov cl,al
    mov dx,[bp+6]
    cmp dx,H
    jge .end
    or dx,dx
    jns .bottom

    ; Skip source rows above the visible screen.
    add cx,dx
    jle .end
    neg dx
    shl dx,1
    shl dx,1
    shl dx,1
    shl dx,1
    add si,dx
    xor dx,dx
.bottom:
    mov ax,H
    sub ax,dx
    cmp cx,ax
    jle .width
    mov cx,ax
.width:
    mov bx,[bp+4]
    cmp bx,W
    jge .end
    cmp bx,-16
    jle .end
    push cx
    mov cx,16
    xor ax,ax
    or bx,bx
    jns .right
    mov ax,bx
    neg ax
    add cx,bx
    xor bx,bx
.right:
    mov di,W
    sub di,bx
    cmp cx,di
    jle .origin
    mov cx,di
.origin:
    cmp word [bp+10],0
    je .source
    neg ax
    add ax,16
    sub ax,cx
.source:
    add si,ax
    call2 offsetXY,bx,dx
    mov di,ax
    mov bx,cx
    pop dx
    cmp word [bp+10],0
    jne .mirrorStart

    ; Separate loops keep clipping and facing tests outside the pixel loop.
.row:
    push si
    push di
    mov cx,bx
.pixel:
    lodsb
    or al,al
    jz .blank
    mov [es:di],al
.blank:
    inc di
    loop .pixel
    pop di
    pop si
    add si,16
    add di,W
    dec dx
    jnz .row
    jmp .end
.mirrorStart:
    add di,bx
    dec di
.mirrorRow:
    push si
    push di
    mov cx,bx
.mirrorPixel:
    lodsb
    or al,al
    jz .mirrorBlank
    mov [es:di],al
.mirrorBlank:
    dec di
    loop .mirrorPixel
    pop di
    pop si
    add si,16
    add di,W
    dec dx
    jnz .mirrorRow
.end:
    finish 8

; drawTile(x,y,code) -- draw a coin, flag or opaque tile. No clobbers.
drawTile:
    begin
    mov bx,[bp+4]
    mov dx,[bp+6]
    mov si,[bp+8]
    cmp si,11
    jne .flag
    call4 sprite,bx,dx,K(coinArt),K(0)
    jmp .end
.flag:
    cmp si,12
    jne .solid
    call5 fillRect,bx,dx,K(3),K(16),K(15)
    cmp dx,32
    jne .end
    add bx,3
    call5 fillRect,bx,dx,K(12),K(7),K(12)
    jmp .end
.solid:
    mov ax,si
    dec ax
    mov cl,8
    shl ax,cl
    mov si,tileImages
    add si,ax
    mov cx,16
    or bx,bx
    jns .rightEdge
    add cx,bx
    sub si,bx
    xor bx,bx
.rightEdge:
    mov ax,W
    sub ax,bx
    cmp cx,ax
    jle .copy
    mov cx,ax
.copy:
    call2 offsetXY,bx,dx
    mov di,ax
    mov bx,cx
    mov dx,16
    cmp bx,16
    jne .partial
.fullRow:
    mov cx,8
    rep movsw
    add di,W-16
    dec dx
    jnz .fullRow
    jmp .end
.partial:
    mov cx,bx
    rep movsb
    sub si,bx
    add si,16
    sub di,bx
    add di,W
    dec dx
    jnz .partial
.end:
    finish 6

; drawMap -- draw the castle and visible section of the map. No args/clobbers.
drawMap:
    begin
    mov bx,61*16
    sub bx,[camera]
    call5 fillRect,bx,K(112),K(42),K(48),K(8)
    add bx,12
    call5 fillRect,bx,K(136),K(15),K(24),K(0)
    mov ax,[camera]
    mov cl,4
    shr ax,cl
    mov si,map+COLS
    add si,ax
    mov dx,16
.row:
    mov bx,[camera]
    and bx,15
    neg bx
    mov di,si
.col:
    xor ax,ax
    mov al,[di]
    or ax,ax
    jz .next
    call3 drawTile,bx,dx,ax
.next:
    inc di
    add bx,16
    cmp bx,W
    jl .col
    add si,COLS
    add dx,16
    cmp dx,192
    jl .row
    finish 0

; labelText(x,y,string,color) -- render fixed-position 3x5 glyphs. No clobbers.
labelText:
    begin
    call2 offsetXY,word [bp+4],word [bp+6]
    mov di,ax
    mov si,[bp+8]
.char:
    xor ax,ax
    lodsb
    or al,al
    jz .end
    sub al,32
    shl ax,1
    mov bx,ax
    mov bx,[font+bx]
    mov ax,[bp+10]
    push di
    mov dx,5
.row:
    mov cx,3
.bit:
    shl bx,1
    jnc .blank
    mov [es:di],al
.blank:
    inc di
    loop .bit
    add di,W-3
    dec dx
    jnz .row
    pop di
    add di,4
    jmp .char
.end:
    finish 8

; number(x,y,low,high,digits) -- draw zero-padded unsigned decimal. No clobbers.
number:
    begin
    mov si,[bp+8]
    mov di,[bp+10]
    mov bx,10
    mov cx,[bp+12]
.divide:
    xor dx,dx
    mov ax,di
    div bx
    mov di,ax
    mov ax,si
    div bx
    mov si,ax
    push dx
    loop .divide
    mov cx,[bp+12]
    mov si,digits
.pop:
    pop ax
    add al,'0'
    mov [si],al
    inc si
    loop .pop
    mov byte [si],0
    call4 labelText,word [bp+4],word [bp+6],K(digits),K(15)
    finish 10

; hud -- draw score, coins, world, clock, lives and hearts. No args/clobbers.
hud:
    begin
    call5 fillRect,K(0),K(0),K(W),K(16),K(1)
    call4 labelText,K(4),K(5),K(sScore),K(14)
    call5 number,K(28),K(5),word [score],word [score+2],K(6)
    call4 labelText,K(62),K(5),K(sCoins),K(14)
    call5 number,K(94),K(5),word [coins],K(0),K(2)
    call4 labelText,K(113),K(5),K(sWorld),K(15)
    call4 labelText,K(165),K(5),K(sTime),K(14)
    call5 number,K(186),K(5),word [clock],K(0),K(3)
    call4 labelText,K(210),K(5),K(sLives),K(14)
    call5 number,K(242),K(5),word [lives],K(0),K(2)
    call4 sprite,K(275),K(0),K(heart),K(0)
    mov bx,emptyHeart
    cmp word [hp],2
    jne .draw
    mov bx,heart
.draw:
    call4 sprite,K(293),K(0),bx,K(0)
    finish 0

; scene -- draw tiles, actors, Mario and HUD in layer order. No args/clobbers.
scene:
    begin
    call drawMap
    cmp word [popAge],0
    je .bodies
    mov bx,[popX]
    sub bx,[camera]
    mov dx,[popY]
    sub dx,12
    add dx,[popAge]
    call4 sprite,bx,dx,K(coinArt),K(0)
.bodies:
    mov si,enemies
.actor:
    xor bx,bx
    mov bl,[si+KIND]
    or bl,bl
    jz .next
    shl bx,1
    mov di,[artTable+bx]
    mov bx,[si+X]
    sub bx,[camera]
    xor cx,cx
    cmp word [si+VX],0
    jge .draw
    inc cx
.draw:
    call4 sprite,bx,word [si+Y],di,cx
.next:
    add si,SIZEOF
    cmp si,actorsEnd
    jb .actor
    cmp word [blink],0
    je .pose
    test word [phase],1
    jnz .hud
.pose:
    mov si,poses
    cmp word [hp],2
    jne .small
    add si,6
.small:
    cmp word [ground],0
    jne .standing
    add si,4
    jmp .hero
.standing:
    cmp word [hero+VX],0
    je .hero
    add si,2
.hero:
    mov bx,[hero+X]
    sub bx,[camera]
    call4 sprite,bx,word [hero+Y],word [si],word [mirror]
.hud:
    call hud
    finish 0

; render -- compose one frame in ES and copy it to VGA. No args/clobbers.
render:
    begin
    xor di,di
    mov ax,0909h
    mov cx,32000
    rep stosw
    mov bx,[state]
    cmp bx,TITLE
    je .title
    cmp bx,LOST
    je .lost
    cmp bx,CLEAR
    je .clear
    cmp bx,OVER
    je .over
    call scene
    cmp bx,PAUSED
    jne .flip
    call5 fillRect,K(113),K(83),K(94),K(25),K(1)
    call4 labelText,K(148),K(93),K(sPause),K(15)
    jmp .flip
.title:
    call5 fillRect,K(45),K(35),K(230),K(127),K(11)
    call5 fillRect,K(47),K(37),K(226),K(123),K(1)
    call4 labelText,K(124),K(52),K(sTitle),K(14)
    call4 sprite,K(103),K(83),K(stand),K(0)
    call4 labelText,K(137),K(86),K(sStart),K(15)
    call4 labelText,K(137),K(106),K(sExit),K(15)
    mov dx,85
    cmp word [menu],0
    je .highlight
    add dx,20
.highlight:
    call5 fillRect,K(128),dx,K(4),K(7),K(14)
    mov bx,96
    xor si,si
.swatch:
    call5 fillRect,bx,K(141),K(8),K(3),si
    add bx,8
    inc si
    cmp si,16
    jb .swatch
    jmp .flip
.lost:
    call4 labelText,K(140),K(77),K(sWorld),K(15)
    call4 sprite,K(138),K(94),K(stand),K(0)
    call5 number,K(163),K(100),word [lives],K(0),K(2)
    jmp .flip
.clear:
    call4 labelText,K(132),K(66),K(sClear),K(14)
    call4 labelText,K(110),K(104),K(sCoins),K(14)
    call5 number,K(148),K(104),word [coins],K(0),K(2)
    call4 labelText,K(170),K(104),K(sTime),K(14)
    call5 number,K(194),K(104),word [clock],K(0),K(3)
    jmp .result
.over:
    call4 labelText,K(142),K(66),K(sOver),K(12)
.result:
    call4 labelText,K(129),K(87),K(sScore),K(14)
    call5 number,K(159),K(87),word [score],word [score+2],K(6)
    call4 labelText,K(124),K(129),K(sReturn),K(15)
.flip:
    push ds
    push es
    push es
    pop ds
    mov ax,0a000h
    mov es,ax
    xor si,si
    xor di,di
    mov cx,32000
    rep movsw
    pop es
    pop ds
    finish 0

states dw titleStep,playStep,pauseStep,deathStep,lostStep,winStep,endStep,endStep
stompTable dw 100,200,400,500,800,1000,2000,4000,5000,8000
flagTable dw 5000,5000,5000,5000,2000,800,400,400,100

; Ten opaque tiles. Each occupies exactly 16*16 bytes.
tileImages:
    ; Ground
    times 16 db 6
    times 2 db 6,2,2,2,2,2,2,2,2,2,2,2,2,2,2,6
    times 208 db 6

    ; Brick
    times 16 db 4
    times 2 db 4,12,12,12,12,12,12,12,12,12,12,12,12,12,12,4
    times 64 db 4
    db 4,6,6,6,6,6,6,6,6,6,6,6,6,6,6,4
    times 7 db 4,4,4,4,4,4,4,6,4,4,4,4,4,4,4,4
    times 16 db 4

    ; Coin and mushroom question blocks share the same image.
    %rep 2
        times 16 db 6
        times 2 db 6,14,14,14,14,14,14,14,14,14,14,14,14,14,14,6
        times 16 db 6
        times 2 db 6,6,6,6,6,6,15,15,15,15,15,6,6,6,6,6
        db 6,6,6,6,6,6,6,6,6,15,15,6,6,6,6,6
        db 6,6,6,6,6,6,6,15,15,15,15,6,6,6,6,6
        times 2 db 6,6,6,6,6,6,6,15,15,15,6,6,6,6,6,6
        times 32 db 6
        db 6,6,6,6,6,6,6,15,6,6,6,6,6,6,6,6
        times 48 db 6
    %endrep

    ; Used block
    times 16 db 8
    times 2 db 8,7,7,7,7,7,7,7,7,7,7,7,7,7,7,8
    times 208 db 8

    ; Pipe tiles
    %rep 4
        times 16 db 2
        times 2 db 2,10,10,10,10,10,10,10,10,10,10,10,10,10,10,2
        times 208 db 2
    %endrep

    ; Stair
    times 16 db 6
    times 2 db 6,14,14,14,14,14,14,14,14,14,14,14,14,14,14,6
    times 208 db 6

poses dw stand,runPose,jumpPose,bigStand,bigRun,bigJump
artTable dw 0,goomba,koopa,flatArt,shell,shell,mushroom

sTitle  db 'SUPER MARIO ENGINE',0
sStart  db 'START GAME',0
sExit   db 'EXIT',0
sPause  db 'PAUSED',0
sOver   db 'GAME OVER',0
sClear  db 'LEVEL COMPLETE',0
sReturn db 'ENTER FOR TITLE',0
sScore  db 'SCORE',0
sWorld  db 'WORLD 1-1',0
sLives  db 'LIVES X',0
sTime   db 'TIME',0
sCoins  db 'COINS X',0

; Each word stores two horizontal pixels of the same VGA colour.
c0  equ 0
c2  equ 514
c3  equ 771
c6  equ 1542
c7  equ 1799
c8  equ 2056
c9  equ 2313
c10 equ 2570
c12 equ 3084
c14 equ 3598
c15 equ 3855

stand: db 16
    times 2 dw c0,c0,c3,c12,c12,c0,c0,c0
    times 2 dw c0,c3,c12,c12,c12,c12,c0,c0
    times 2 dw c0,c0,c6,c14,c15,c15,c0,c0
    times 2 dw c0,c0,c6,c14,c14,c6,c14,c0
    times 2 dw c0,c0,c12,c9,c9,c12,c0,c0
    times 2 dw c0,c14,c12,c12,c9,c12,c14,c0
    times 2 dw c0,c0,c3,c9,c9,c3,c0,c0
    times 2 dw c0,c0,c6,c0,c0,c6,c6,c0

runPose: db 16
    times 2 dw c0,c0,c3,c12,c12,c0,c0,c0
    times 2 dw c0,c3,c12,c12,c12,c12,c0,c0
    times 2 dw c0,c0,c6,c14,c15,c15,c0,c0
    times 2 dw c0,c0,c6,c14,c14,c6,c14,c0
    times 2 dw c0,c0,c12,c9,c9,c12,c0,c0
    times 2 dw c0,c14,c12,c12,c9,c12,c14,c0
    times 2 dw c0,c3,c9,c0,c0,c9,c3,c0
    times 2 dw c6,c6,c0,c0,c0,c0,c6,c6

jumpPose: db 16
    times 2 dw c0,c0,c3,c12,c12,c0,c0,c0
    times 2 dw c0,c3,c12,c12,c12,c12,c0,c0
    times 2 dw c0,c0,c6,c14,c15,c15,c0,c0
    times 2 dw c0,c0,c6,c14,c14,c6,c14,c0
    times 2 dw c0,c14,c12,c9,c9,c12,c14,c0
    times 2 dw c0,c0,c12,c9,c9,c12,c0,c0
    times 2 dw c0,c6,c6,c9,c9,c3,c0,c0
    times 2 dw c0,c0,c0,c0,c0,c6,c6,c0

bigStand: db 32
    times 4 dw c0,c0,c3,c12,c12,c0,c0,c0
    times 4 dw c0,c3,c12,c12,c12,c12,c0,c0
    times 4 dw c0,c0,c6,c14,c15,c15,c0,c0
    times 4 dw c0,c0,c6,c14,c14,c6,c14,c0
    times 4 dw c0,c0,c12,c9,c9,c12,c0,c0
    times 4 dw c0,c14,c12,c12,c9,c12,c14,c0
    times 4 dw c0,c0,c3,c9,c9,c3,c0,c0
    times 4 dw c0,c0,c6,c0,c0,c6,c6,c0

bigRun: db 32
    times 4 dw c0,c0,c3,c12,c12,c0,c0,c0
    times 4 dw c0,c3,c12,c12,c12,c12,c0,c0
    times 4 dw c0,c0,c6,c14,c15,c15,c0,c0
    times 4 dw c0,c0,c6,c14,c14,c6,c14,c0
    times 4 dw c0,c0,c12,c9,c9,c12,c0,c0
    times 4 dw c0,c14,c12,c12,c9,c12,c14,c0
    times 4 dw c0,c3,c9,c0,c0,c9,c3,c0
    times 4 dw c6,c6,c0,c0,c0,c0,c6,c6

bigJump: db 32
    times 4 dw c0,c0,c3,c12,c12,c0,c0,c0
    times 4 dw c0,c3,c12,c12,c12,c12,c0,c0
    times 4 dw c0,c0,c6,c14,c15,c15,c0,c0
    times 4 dw c0,c0,c6,c14,c14,c6,c14,c0
    times 4 dw c0,c14,c12,c9,c9,c12,c14,c0
    times 4 dw c0,c0,c12,c9,c9,c12,c0,c0
    times 4 dw c0,c6,c6,c9,c9,c3,c0,c0
    times 4 dw c0,c0,c0,c0,c0,c6,c6,c0

goomba: db 16
    times 2 dw c0,c0,c0,c6,c6,c0,c0,c0
    times 2 dw c0,c0,c6,c6,c6,c6,c0,c0
    times 2 dw c0,c6,c6,c6,c6,c6,c6,c0
    times 2 dw c0,c6,c15,c6,c6,c15,c6,c0
    times 2 dw c6,c6,c15,c6,c6,c15,c6,c6
    times 2 dw c0,c6,c6,c14,c14,c6,c6,c0
    times 2 dw c0,c0,c6,c6,c6,c6,c0,c0
    times 2 dw c0,c8,c8,c0,c0,c8,c8,c0

flatArt: db 16
    times 10 dw c0,c0,c0,c0,c0,c0,c0,c0
    times 2 dw c0,c0,c6,c6,c6,c6,c0,c0
    times 2 dw c0,c6,c15,c6,c6,c15,c6,c0
    times 2 dw c0,c8,c8,c6,c6,c8,c8,c0

koopa: db 16
    times 2 dw c0,c0,c0,c0,c14,c14,c0,c0
    times 2 dw c0,c0,c0,c14,c8,c14,c14,c0
    times 2 dw c0,c0,c2,c2,c14,c14,c0,c0
    times 2 dw c0,c2,c10,c10,c2,c14,c0,c0
    times 2 dw c2,c10,c2,c2,c10,c2,c0,c0
    times 2 dw c0,c2,c2,c2,c2,c0,c0,c0
    times 2 dw c0,c0,c14,c14,c0,c14,c0,c0
    times 2 dw c0,c6,c6,c0,c0,c6,c6,c0

shell: db 16
    times 4 dw c0,c0,c0,c0,c0,c0,c0,c0
    times 2 dw c0,c0,c0,c2,c2,c0,c0,c0
    times 2 dw c0,c0,c2,c10,c10,c2,c0,c0
    times 2 dw c0,c2,c10,c2,c2,c10,c2,c0
    times 2 dw c2,c10,c2,c10,c10,c2,c10,c2
    times 2 dw c0,c14,c14,c14,c14,c14,c14,c0
    times 2 dw c0,c0,c6,c6,c6,c6,c0,c0

mushroom: db 16
    times 2 dw c0,c0,c0,c12,c12,c0,c0,c0
    times 2 dw c0,c0,c15,c12,c12,c15,c0,c0
    times 2 dw c0,c15,c15,c12,c12,c15,c15,c0
    times 2 dw c12,c12,c12,c12,c12,c12,c12,c12
    times 2 dw c0,c14,c14,c14,c14,c14,c14,c0
    times 2 dw c0,c0,c14,c8,c8,c14,c0,c0
    times 2 dw c0,c0,c14,c14,c14,c14,c0,c0
    times 2 dw c0,c0,c0,c14,c14,c0,c0,c0

coinArt: db 16
    times 2 dw c0,c0,c0,c14,c14,c0,c0,c0
    times 2 dw c0,c0,c14,c6,c6,c14,c0,c0
    times 8 dw c0,c0,c14,c15,c14,c6,c0,c0
    times 2 dw c0,c0,c14,c6,c6,c14,c0,c0
    times 2 dw c0,c0,c0,c14,c14,c0,c0,c0

heart: db 16
    times 2 dw c0,c0,c0,c0,c0,c0,c0,c0
    times 2 dw c0,c12,c12,c0,c0,c12,c12,c0
    times 4 dw c12,c12,c12,c12,c12,c12,c12,c12
    times 2 dw c0,c12,c12,c12,c12,c12,c12,c0
    times 2 dw c0,c0,c12,c12,c12,c12,c0,c0
    times 2 dw c0,c0,c0,c12,c12,c0,c0,c0
    times 2 dw c0,c0,c0,c0,c0,c0,c0,c0

emptyHeart: db 16
    times 2 dw c0,c0,c0,c0,c0,c0,c0,c0
    times 2 dw c0,c7,c7,c0,c0,c7,c7,c0
    times 2 dw c7,c0,c0,c7,c7,c0,c0,c7
    times 2 dw c7,c0,c0,c0,c0,c0,c0,c7
    times 2 dw c0,c7,c0,c0,c0,c0,c7,c0
    times 2 dw c0,c0,c7,c0,c0,c7,c0,c0
    times 2 dw c0,c0,c0,c7,c7,c0,c0,c0
    times 2 dw c0,c0,c0,c0,c0,c0,c0,c0

; Five rows of three glyph bits are stored in the high 15 bits of each word.
font:
    times 13 dw 0
    dw 896,0,0
    dw 63198,22830,59342,59294,46994
    dw 62366,62430,58514,63454,63390
    times 7 dw 0
    dw 22490,55132,62030,55004,62286,62280
    dw 62174,47066,59694,9428,46938,37454
    dw 49114,49146,63198,63432,63222,63322
    dw 62366,59684,46814,46804,47098,46426
    dw 46372,58702

; Immutable 64-column level.
original:
    times 128 db 0

    ; Rows 2 through 5 contain the upper flagpole.
    %rep 4
        times 59 db 0
        db 12,0,0,0,0
    %endrep

    ; Row 6
    db 0,0,0,0,0,0,0,11,0,0,0,11,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,11,0,0,0,0,0,11
    db 0,0,0,0,0,0,0,0,0,0,0,0,11,0,0,0
    db 0,0,0,0,0,0,11,0,10,0,0,12,0,0,0,0

    ; Row 7
    db 0,0,0,0,0,4,0,3,0,0,2,2,2,0,0,11
    db 0,0,0,11,11,0,0,0,0,3,0,4,0,0,2,2
    db 2,0,0,0,11,0,0,0,0,0,0,6,7,0,0,0
    db 3,0,0,0,0,0,0,10,10,0,0,12,0,0,0,0

    ; Row 8
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6
    db 7,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,8,9,0,0,0
    db 0,0,0,11,0,0,10,10,10,0,0,12,0,0,0,0

    ; Row 9
    db 0,0,0,11,0,0,0,0,0,0,0,0,0,0,0,8
    db 9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,11,0,0,0,8,9,0,0,0
    db 0,0,0,0,0,10,10,10,10,0,0,10,0,0,0,0

    ; Rows 10 and 11 have matching pits.
    %rep 2
        times 19 db 1
        db 0,0
        times 14 db 1
        db 0,0,0
        times 26 db 1
    %endrep

; Starting records use the same layout as the working actor table.
spawn:
    db 0
    dw 32
    db 0
    dw 144,0,0
    db 0,0,16,0

    db 0
    dw 188
    db 0
    dw 144,-128,0
    db GOOM,0,16,0

    db 0
    dw 229
    db 0
    dw 144,-192,0
    db KOOP,0,16,0

    db 0
    dw 370
    db 0
    dw 144,-128,0
    db GOOM,0,16,0

    db 0
    dw 482
    db 0
    dw 144,-192,0
    db KOOP,0,16,0

    db 0
    dw 520
    db 0
    dw 144,-128,0
    db GOOM,0,16,0

    db 0
    dw 786
    db 0
    dw 144,-128,0
    db GOOM,0,16,0

    %rep 2
        db 0
        dw 0
        db 0
        dw 0,0,0
        db 0,0,16,0
    %endrep

map     times COLS*12 db 0
hero    times SIZEOF db 0
enemies times 6*SIZEOF db 0
items   times 2*SIZEOF db 0
actorsEnd:

; Reset this complete range whenever a life starts.
lifeData:
camera   dw 0
ground   dw 0
mirror   dw 0
hp       dw 0
blink    dw 0
chain    dw 0
prevFeet dw 0
headHit  dw 0
clock    dw 0
subsec   dw 0
age      dw 0
phase    dw 0
slideY   dw 0
popAge   dw 0
popX     dw 0
popY     dw 0
fatal    dw 0
jumpLeft db 0
lifeEnd:

score  dd 0
coins  dw 0
lives  dw 0
state  dw TITLE
menu   dw 0
buffer dw 0

; Stored arguments allow native 8086 PUSH instructions at call sites.
arg_200     dw 200
arg_0       dw 0
arg_1       dw 1
arg_hero    dw hero
arg_16      dw 16
arg_500     dw 500
arg_400     dw 400
arg_1000    dw 1000
arg_50      dw 50
arg_11      dw 11
arg_12      dw 12
arg_hero_FY dw hero+FY
arg_coinArt dw coinArt
arg_15      dw 15
arg_3       dw 3
arg_7       dw 7
arg_2       dw 2
arg_14      dw 14
arg_6       dw 6
arg_8       dw 8
arg_5       dw 5
arg_4       dw 4
arg_48      dw 48
arg_42      dw 42
arg_112     dw 112
arg_24      dw 24
arg_136     dw 136
arg_digits  dw digits
arg_W       dw W
arg_sScore  dw sScore
arg_28      dw 28
arg_sCoins  dw sCoins
arg_62      dw 62
arg_94      dw 94
arg_sWorld  dw sWorld
arg_113     dw 113
arg_sTime   dw sTime
arg_165     dw 165
arg_186     dw 186
arg_sLives  dw sLives
arg_210     dw 210
arg_242     dw 242
arg_heart   dw heart
arg_275     dw 275
arg_293     dw 293
arg_25      dw 25
arg_83      dw 83
arg_sPause  dw sPause
arg_93      dw 93
arg_148     dw 148
arg_127     dw 127
arg_230     dw 230
arg_35      dw 35
arg_45      dw 45
arg_123     dw 123
arg_226     dw 226
arg_37      dw 37
arg_47      dw 47
arg_sTitle  dw sTitle
arg_52      dw 52
arg_124     dw 124
arg_stand   dw stand
arg_103     dw 103
arg_sStart  dw sStart
arg_86      dw 86
arg_137     dw 137
arg_sExit   dw sExit
arg_106     dw 106
arg_128     dw 128
arg_141     dw 141
arg_77      dw 77
arg_140     dw 140
arg_138     dw 138
arg_100     dw 100
arg_163     dw 163
arg_sClear  dw sClear
arg_66      dw 66
arg_132     dw 132
arg_104     dw 104
arg_110     dw 110
arg_170     dw 170
arg_194     dw 194
arg_sOver   dw sOver
arg_142     dw 142
arg_87      dw 87
arg_129     dw 129
arg_159     dw 159
arg_sReturn dw sReturn

oldTick   dd 0
oldKey    dd 0
pending   dw 0
biosPhase dw 0
lastKey   db RIGHT

; Each pair is adjacent so one block copy snapshots both input tables.
held    times 128 db 0
pressed times 128 db 0
keys    times 128 db 0
edge    times 128 db 0
digits  times 7 db 0

align 2, db 0
times 1536 db 0
stackTop: