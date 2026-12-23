/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i][j] * x[j]   (lower triangular, row-major)
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX (256-bit loads/FMA-free mul+add), SSE-width VEX ops for tails.
 */
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx          /* rbx = n */
    mov     %rsi, %r13          /* r13 = L */
    mov     %rdx, %rbp          /* rbp = x */
    mov     %rcx, %r12          /* r12 = y */

    xor     %r14d, %r14d        /* r14 = row index i = 0 */

.Lrow_loop:
    cmp     %rbx, %r14          /* i >= n ? */
    jae     .Ldone

    lea     1(%r14), %r15       /* r15 = len = i + 1 (elements in row) */

    /* r10 = L + i * n * 8   (row pointer) */
    mov     %r14, %rax
    imul    %rbx, %rax
    lea     (%r13,%rax,8), %r10

    mov     %rbp, %rdx          /* rdx = running pointer into x */

    vxorpd  %ymm0, %ymm0, %ymm0 /* 4-wide accumulator */
    vxorpd  %xmm1, %xmm1, %xmm1 /* 2-wide accumulator */
    vxorpd  %xmm5, %xmm5, %xmm5 /* scalar accumulator */

    /* 4 doubles at a time */
.Lvec4:
    cmp     $4, %r15
    jb      .Lvec2
    vmovupd (%r10), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %r10
    add     $32, %rdx
    sub     $4, %r15
    jmp     .Lvec4

    /* 2 doubles at a time */
.Lvec2:
    cmp     $2, %r15
    jb      .Lscalar
    vmovupd (%r10), %xmm2
    vmulpd  (%rdx), %xmm2, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    add     $16, %r10
    add     $16, %rdx
    sub     $2, %r15

    /* remaining 1 element, if any */
.Lscalar:
    test    %r15, %r15
    jz      .Lstore
    vmovsd  (%r10), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    add     $8, %r10
    add     $8, %rdx
    dec     %r15
    jmp     .Lscalar

.Lstore:
    /* combine partial sums: ymm0 lanes + xmm1 lanes + scalar */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0     /* lanes: [s0+s2, s1+s3] */
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm0, %xmm0
    /* horizontal reduction of the two doubles in xmm0 */
    vpermilpd $1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12)

    add     $8, %r12
    inc     %r14
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   trmv, .-trmv
