    .text
    .globl mm3
    .p2align 4

mm3:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    rdi
    push    rsi
    push    rdx
    push    rcx
    push    r8
    push    r9

    mov     r14, [rsp+8]    # ni
    mov     r15, [rsp+16]   # nj
    mov     r13, [rsp+24]   # nk
    mov     r12, [rsp+32]   # nl
    mov     rbx,  [rsp+40]  # nm
    mov     rbp,  [rsp+48]  # E
    mov     rdi, [rsp+56]   # A
    mov     rsi, [rsp+64]   # B
    mov     rdx, [rsp+72]   # F
    mov     rcx, [rsp+80]   # C
    mov     r8,  [rsp+88]   # D
    mov     r9,  [rsp+96]   # G

    # P1: E = A*B
    mov     r10, r15
    and     r10, -4
    xor     r11, r11
.Lp1_i:
    cmp     r11, r14
    jge     .Lp1_end
    mov     rax, r11
    imul    rax, r15
    lea     rax, [rbp+rax*8]
    mov     r12, rax
    mov     rax, r11
    imul    rax, r13
    lea     r8, [rdi+rax*8]
    vxorpd  ymm0, ymm0, ymm0
    mov     rax, r10
    shr     rax, 4
    lea     rcx, [r12+rax*16-16]
.Lp1_zv:
    vmovupd [rcx], ymm0
    sub     rcx, 16
    dec     rax
    jnz     .Lp1_zv
    mov     rax, r15
    sub     rax, r10
    lea     rcx, [r12+r10*8]
.Lp1_zs:
    movq    [rcx], xmm0
    add     rcx, 8
    dec     rax
    jnz     .Lp1_zs
    xor     rax, rax
.Lp1_k:
    cmp     rax, r13
    jge     .Lp1_ke
    vbroadcastsd ymm1, [r8+rax*8]
    mov     rcx, rax
    imul    rcx, r15
    lea     rcx, [rsi+rcx*8]
    mov     rax, r10
    shr     rax, 4
.Lp1_kv:
    vmulpd  ymm2, ymm1, [rcx+rax*16-16]
    vaddpd  [r12+rax*16-16], [r12+rax*16-16], ymm2
    dec     rax
    jnz     .Lp1_kv
    mov     rax, r15
    sub     rax, r10
    lea     rcx, [r12+r10*8]
    lea     r9, [rsi+r10*8]
    # r9 is wrong, need B_row + r10*8
    jmp     .Lp1_ke
.Lp1_ke:
    inc     r11
    cmp     r11, r14
    jl      .Lp1_i
.Lp1_end:
    vzeroupper
    add     rsp, 72
    ret
