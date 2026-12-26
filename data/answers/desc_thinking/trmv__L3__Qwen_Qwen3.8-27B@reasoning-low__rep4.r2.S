    .text
    .globl trmv
    .type trmv, @function
    .size trmv, . - trmv

trmv:
    # rdi=n, rsi=L, rdx=x, rcx=y
    mov     r8, rdi
    test    r8, r8
    jle     .Ldone
    xor     r9, r9

.Lrow:
    # r9 = i; compute row pointer &L[i*n]
    mov     r10, r9
    imul    r10, r8
    lea     r11, [rsi + r10*8]
    mov     rax, rdx

    # number of full 8-element groups
    lea     r10, [r9 + 1]
    shr     r10, 3

    vpxor   ymm0, ymm0, ymm0
    vpxor   ymm1, ymm1, ymm1
    vpxor   xmm3, xmm3, xmm3

    test    r10, r10
    jz      .Lrem

.Lvec:
    vmulpd  ymm2, (r11), (rax)
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm2, 32(r11), 32(rax)
    vaddpd  ymm1, ymm1, ymm2
    add     r11, $64
    add     rax, $64
    dec     r10
    jnz     .Lvec

.Lrem:
    # remaining = (i+1) mod 8
    lea     r10, [r9 + 1]
    and     r10, $7
    test    r10, r10
    jz      .Lhsum

    /* handle 4-wide chunk when remainder is at least 4 */
    cmp     r10, $4
    jb      .Lscalar
    vmulpd  ymm2, (r11), (rax)
    vaddpd  ymm0, ymm0, ymm2
    add     r11, $32
    add     rax, $32
    mov     r10, $3

.Lscalar:
    test    r10, r10
    jz      .Lhsum
.Ltail:
    vmulpd  xmm2, (r11), (rax)
    vaddpd  xmm3, xmm3, xmm2
    add     r11, $8
    add     rax, $8
    dec     r10
    jnz     .Ltail

.Lhsum:
    # ymm0 = [s0,s1,s2,s3], ymm1 = [s4,s5,s6,s7], xmm3 = tail
    vaddpd  ymm0, ymm0, ymm1
    # horizontal sum of 4 doubles in xmm0
    movhlps xmm2, xmm0
    vaddpd  xmm2, xmm2, xmm0
    movhlps xmm2, xmm2
    vaddsd  xmm2, xmm2, xmm0
    vaddsd  xmm2, xmm2, xmm3

    movq    (rcx, r9*8), xmm2

    inc     r9
    cmp     r9, r8
    jl      .Lrow

.Ldone:
    ret
