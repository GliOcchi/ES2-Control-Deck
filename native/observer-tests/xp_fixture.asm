option casemap:none
PUBLIC xp_fixture
.code
; float fixture(component, player, owner, entry, Snapshot*).
; Only executes arithmetic copied into a private test buffer, never game functions.
xp_fixture PROC FRAME
    mov r10,r9
    mov r11,qword ptr [rsp+28h]
    push rbx
    .pushreg rbx
    push rsi
    .pushreg rsi
    push rdi
    .pushreg rdi
    sub rsp,20h
    .allocstack 20h
    .endprolog
    mov rbx,rcx
    mov rsi,rdx
    mov rdi,r8
    mov r9,r11
    mov rax,1122334455667788h
    mov rcx,2233445566778899h
    mov rdx,33445566778899aah
    mov r8,445566778899aabbh
    mov r11,5566778899aabbcch
    pcmpeqd xmm0,xmm0
    pcmpeqd xmm1,xmm1
    pcmpeqd xmm2,xmm2
    pcmpeqd xmm3,xmm3
    pcmpeqd xmm4,xmm4
    pcmpeqd xmm5,xmm5
    test rax,rax
    pushfq
    pop qword ptr [r9+48]
    stmxcsr dword ptr [r9+160]
    call r10
    mov qword ptr [r9],rax
    mov qword ptr [r9+8],rcx
    mov qword ptr [r9+16],rdx
    mov qword ptr [r9+24],r8
    mov qword ptr [r9+32],r10
    mov qword ptr [r9+40],r11
    pushfq
    pop qword ptr [r9+56]
    movdqu xmmword ptr [r9+64],xmm0
    movdqu xmmword ptr [r9+80],xmm1
    movdqu xmmword ptr [r9+96],xmm2
    movdqu xmmword ptr [r9+112],xmm3
    movdqu xmmword ptr [r9+128],xmm4
    movdqu xmmword ptr [r9+144],xmm5
    stmxcsr dword ptr [r9+164]
    movss xmm0,dword ptr [rbx+0b8h]
    add rsp,20h
    pop rdi
    pop rsi
    pop rbx
    ret
xp_fixture ENDP
END

