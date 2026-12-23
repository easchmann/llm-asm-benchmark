    .text
    .globl trmv
    .type trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 *
 * y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0 : nothing to do */

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12              /* r12 = n */
    movq    %rsi, %r13              /* r13 = row pointer = &L[i*n] */
    xorq    %rbx, %rbx              /* rbx = i = 0 */

    leaq    (,%r12,8), %r11         /* r11 = n*8 = row stride in bytes */

.Lrow:
    /* length of this dot product: m = i+1 */
    leaq    1(%rbx), %rbp           /* rbp = m */

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    xorq    %rax, %rax              /* j = 0 */

    /* ---- 16 doubles per iteration ---- */
    movq    %rbp, %r8
    andq    $-16, %r8               /* r8 = m rounded down to multiple of 16 */
    jz      .Lcheck8

.Lloop16:
    vmovupd (%r13,%rax,8), %ymm5
    vmovupd 32(%r13,%rax,8), %ymm6
    vmovupd 64(%r13,%rax,8), %ymm7
    vmovupd 96(%r13,%rax,8), %ymm8
    vmulpd  (%rdx,%rax,8), %ymm5, %ymm5
    vmulpd  32(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  64(%rdx,%rax,8), %ymm7, %ymm7
    vmulpd  96(%rdx,%rax,8), %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $16, %rax
    cmpq    %r8, %rax
    jb      .Lloop16

.Lcheck8:
    /* ---- 4 doubles per iteration for the remainder ---- */
    movq    %rbp, %r8
    andq    $-4, %r8                /* r8 = m rounded down to multiple of 4 */
    cmpq    %r8, %rax
    jae     .Lreduce

.Lloop4:
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd  (%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lloop4

.Lreduce:
    /* horizontal reduction of ymm1..ymm4 */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* ---- scalar tail: j = rax .. m-1 ---- */
    cmpq    %rbp, %rax
    jae     .Lstore

.Ltail:
    vmovsd  (%r13,%rax,8), %xmm5
    vmulsd  (%rdx,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbp, %rax
    jb      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%rbx,8)

    addq    %r11, %r13              /* advance to next row */
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jb      .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
