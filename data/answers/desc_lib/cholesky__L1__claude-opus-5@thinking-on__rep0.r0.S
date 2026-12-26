/* call-id: 377722 */
/* long cholesky(long n, double *A)
 * rdi = n, rsi = A  -> rax = 0 on success, j+1 on failure
 * In-place lower-triangular Cholesky factorization, row-major.
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %rbx
    shl     $3, %rbx                /* stride in bytes = n*8 */
    xor     %r8, %r8                /* j = 0 */
    mov     %rsi, %r9               /* rowj = A + j*n */

/* ============================= column loop ============================= */
.Ljloop:
    cmp     %rdi, %r8
    jge     .Ldone

    /* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    mov     %r9, %rax               /* ptr into row j */
    mov     %r8, %rcx               /* count = j */
    cmp     $8, %rcx
    jl      .Lsq4
.Lsq8:
    vmovupd (%rax), %ymm2
    vmovupd 32(%rax), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $64, %rax
    sub     $8, %rcx
    cmp     $8, %rcx
    jge     .Lsq8
.Lsq4:
    cmp     $4, %rcx
    jl      .Lsqred
    vmovupd (%rax), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rax
    sub     $4, %rcx
.Lsqred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    test    %rcx, %rcx
    jz      .Lsqdone
.Lsq1:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rax
    dec     %rcx
    jnz     .Lsq1
.Lsqdone:
    vmovsd  (%r9,%r8,8), %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4     /* d */
    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm4            /* compare d with 0.0 */
    jbe     .Lfail                  /* not (d > 0), incl. NaN */

    vsqrtsd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r8,8)
    vmovapd %xmm4, %xmm8            /* pivot = sqrt(d) */

    /* ---- rows i = j+1 .. n-1 (two at a time) ---- */
    lea     1(%r8), %r12            /* i */
    lea     (%r9,%rbx), %r10        /* row i pointer */

.Lipair:
    lea     1(%r12), %rax
    cmp     %rdi, %rax
    jge     .Lisingle               /* fewer than 2 rows left */

    lea     (%r10,%rbx), %r11       /* row i+1 pointer */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    mov     %r9,  %r13              /* ptr row j */
    mov     %r10, %rax              /* ptr row i */
    mov     %r11, %rdx              /* ptr row i+1 */
    mov     %r8,  %rcx              /* count = j */
    cmp     $8, %rcx
    jl      .Lp4
.Lp8:
    vmovupd (%r13), %ymm4
    vmovupd 32(%r13), %ymm5
    vmovupd (%rax), %ymm6
    vmovupd 32(%rax), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    vmovupd (%rdx), %ymm6
    vmovupd 32(%rdx), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $64, %r13
    add     $64, %rax
    add     $64, %rdx
    sub     $8, %rcx
    cmp     $8, %rcx
    jge     .Lp8
.Lp4:
    cmp     $4, %rcx
    jl      .Lpred
    vmovupd (%r13), %ymm4
    vmovupd (%rax), %ymm6
    vmovupd (%rdx), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm2, %ymm2
    add     $32, %r13
    add     $32, %rax
    add     $32, %rdx
    sub     $4, %rcx
.Lpred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm0, %xmm4
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm2, %xmm2, %xmm2
    test    %rcx, %rcx
    jz      .Lpstore
.Lp1:
    vmovsd  (%r13), %xmm4
    vmovsd  (%rax), %xmm6
    vmovsd  (%rdx), %xmm7
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm2, %xmm2
    add     $8, %r13
    add     $8, %rax
    add     $8, %rdx
    dec     %rcx
    jnz     .Lp1
.Lpstore:
    vmovsd  (%r10,%r8,8), %xmm4
    vmovsd  (%r11,%r8,8), %xmm5
    vsubsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm2, %xmm5, %xmm5
    vdivsd  %xmm8, %xmm4, %xmm4
    vdivsd  %xmm8, %xmm5, %xmm5
    vmovsd  %xmm4, (%r10,%r8,8)
    vmovsd  %xmm5, (%r11,%r8,8)
    add     $2, %r12
    lea     (%r11,%rbx), %r10
    jmp     .Lipair

/* ---- possible single leftover row ---- */
.Lisingle:
    cmp     %rdi, %r12
    jge     .Lnextj
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    mov     %r9,  %r13
    mov     %r10, %rax
    mov     %r8,  %rcx
    cmp     $8, %rcx
    jl      .Ls4
.Ls8:
    vmovupd (%r13), %ymm4
    vmovupd 32(%r13), %ymm5
    vmovupd (%rax), %ymm6
    vmovupd 32(%rax), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    add     $64, %r13
    add     $64, %rax
    sub     $8, %rcx
    cmp     $8, %rcx
    jge     .Ls8
.Ls4:
    cmp     $4, %rcx
    jl      .Lsred
    vmovupd (%r13), %ymm4
    vmovupd (%rax), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    add     $32, %r13
    add     $32, %rax
    sub     $4, %rcx
.Lsred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    test    %rcx, %rcx
    jz      .Lsstore
.Ls1:
    vmovsd  (%r13), %xmm4
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    add     $8, %r13
    add     $8, %rax
    dec     %rcx
    jnz     .Ls1
.Lsstore:
    vmovsd  (%r10,%r8,8), %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vdivsd  %xmm8, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r8,8)

.Lnextj:
    inc     %r8
    add     %rbx, %r9
    jmp     .Ljloop

.Ldone:
    xor     %eax, %eax
    jmp     .Lret
.Lfail:
    lea     1(%r8), %rax
.Lret:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
