.code64
.text
.globl trmv
.type trmv, @function
.size trmv, . - trmv

trmv:
    push    r12
    mov     r8, rdi          # r8 = n
    mov     r9, rdx          # r9 = x
    test    r8, r8
    jle     .Ldone

    xor     r10, r10         # r10 = i (row index)

.Lrow:
    mov     rax, r10
    imul    rax, r8
    lea     r11, [rsi + rax*8]
    mov     rax, r9

    lea     r12, [r10 + 1]
    shr     r12, 3

    vpxor   ymm0, ymm0
    vpxor   ymm1, ymm1
    vpxor   xmm3, xmm3

    test    r12, r12
    jz      .Lrem

.Lvec:
    vmovupd ymm2, (rax)
    vmulpd  (r11), ymm2
    vaddpd  ymm0, ymm2
    vmovupd ymm2, 32(rax)
    vmulpd  32(r11), ymm2
    vaddpd  ymm1, ymm2
    add     r11, $64
    add     rax, $64
    dec     r12
    jnz     .Lvec

.Lrem:
    lea     r12, [r10 + 1]
    and     r12, $7
    test    r12, r12
    jz      .Lhsum

    cmp     r12, $4
    jb      .Lscalar
    vmovupd ymm2, (rax)
    vmulpd  (r11), ymm2
    vaddpd  ymm0, ymm2
    add     r11, $32
    add     rax, $32
    sub     r12, $4

.Lscalar:
    test    r12, r12
    jz      .Lhsum
.Ltail:
    movsd   xmm2, (rax)
    mulsd   xmm2, (r11)
    vaddsd  xmm3, xmm2
    add     r11, $8
    add     rax, $8
    dec     r12
    jnz     .Ltail

.Lhsum:
    vaddpd  ymm0, ymm1
    movhlps xmm2, xmm0
    vaddpd  xmm0, xmm2
    movhlps xmm2, xmm0
    vaddsd  xmm0, xmm2
    vaddsd  xmm0, xmm3
    movsd   (rcx, r10*8), xmm0

    inc     r10
    cmp     r10, r8
    jl      .Lrow

.Ldone:
    pop     r12
    ret
