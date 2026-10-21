; Exact-build, call-free mid-block adapter. No engine/global level writes.
; At the verified site: RBX=XPComponent, RSI=PlayerData, RDI=ESPawn.
; Atomic settings snapshot: low dword=float multiplier, bits 32/33=options.
option casemap:none
EXTERN es2_xp_policy_bits:QWORD
EXTERN es2_xp_scale_original:QWORD
EXTERN es2_xp_scale_continue:QWORD
PUBLIC es2_xp_scale_detour
.const
factor75 REAL4 0.75
factor50 REAL4 0.5
factor25 REAL4 0.25
.code
es2_xp_scale_detour PROC
    pushfq
    push rax
    push rcx
    push rdx
    sub rsp,30h
    movdqu xmmword ptr [rsp],xmm0
    movdqu xmmword ptr [rsp+10h],xmm1
    stmxcsr dword ptr [rsp+20h]
    mov rax,qword ptr [es2_xp_policy_bits]
    mov rdx,rax
    shr rdx,32
    test edx,3
    jz vanilla
    ; Optional arithmetic cannot leak FP status or trap on a rejected overflow.
    ; Keep rounding/DAZ/FTZ settings, mask exceptions locally, restore before leaving.
    mov ecx,dword ptr [rsp+20h]
    or ecx,1f80h
    and ecx,0ffffffc0h
    mov dword ptr [rsp+24h],ecx
    ldmxcsr dword ptr [rsp+24h]
    mov ecx,dword ptr [rbx+0b8h]
    test ecx,80000000h
    jnz vanilla
    cmp ecx,7f800000h
    jae vanilla
    movd xmm0,ecx
    bt rax,32
    jc scaled
    mov ecx,dword ptr [rsi+128h]
    sub ecx,dword ptr [rdi+10b8h]
    test ecx,ecx
    jle scaled
    cmp ecx,1
    je scale75
    cmp ecx,2
    je scale50
    cmp ecx,3
    je scale25
    xorps xmm0,xmm0
    jmp scaled
scale75:
    mulss xmm0,dword ptr [factor75]
    jmp scaled
scale50:
    mulss xmm0,dword ptr [factor50]
    jmp scaled
scale25:
    mulss xmm0,dword ptr [factor25]
scaled:
    bt rax,33
    jnc checked
    movd xmm1,eax
    mulss xmm0,xmm1
checked:
    movd ecx,xmm0
    cmp ecx,7f800000h
    jae vanilla
    movss dword ptr [rbx+0b8h],xmm0
    movdqu xmm0,xmmword ptr [rsp]
    movdqu xmm1,xmmword ptr [rsp+10h]
    ldmxcsr dword ptr [rsp+20h]
    add rsp,30h
    pop rdx
    pop rcx
    pop rax
    popfq
    jmp qword ptr [es2_xp_scale_continue]
vanilla:
    movdqu xmm0,xmmword ptr [rsp]
    movdqu xmm1,xmmword ptr [rsp+10h]
    ldmxcsr dword ptr [rsp+20h]
    add rsp,30h
    pop rdx
    pop rcx
    pop rax
    popfq
    jmp qword ptr [es2_xp_scale_original]
es2_xp_scale_detour ENDP
END

