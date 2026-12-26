    .text
    .globl  trmv
    .type   trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Row-wise lower-triangular matrix-vector multiply:
 *   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 *
 * Register use (caller-saved only, no stack usage):
 *   rax  = pointer to start of current row &L[i*n]
 *   r8   = row index i
 *   r9   = row stride in bytes (8*n)
 *   r10  = remaining element count in current row (starts at i+1)
 *   r11  = byte offset from row start (shared by L and x)
 *   ymm0 = 4-wide accumulator
 *   ymm1/xmm1 = temporary
 */
trmv:
    leaq    (,%rdi,8), %r9          /* r9 = 8*n, row stride in bytes */
    movq    %rsi, %rax              /* rax = &L[0*n], current row start */
    xorl    %r8d, %r8d              /* i = 0 */

.Louter:
    leaq    1(%r8), %r10            /* r10 = m = i+1 elements in this row */
    xorl    %r11d, %r11d            /* byte offset = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0.0 */

    /* Vector part: process 4 doubles per iteration while r10 >= 4 */
.Lvec:
    cmpq    $4, %r10
    jb      .Lreduce
    vmovupd (%rax,%r11), %ymm1      /* L[i*n + j .. j+3] */
    vmulpd  (%rdx,%r11), %ymm1, %ymm1   /* * x[j .. j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r11
    subq    $4, %r10
    jmp     .Lvec

    /* Horizontal reduction: sum the 4 lanes of ymm0 into xmm0[0] */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 = [a1+a3, a1+a3] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = total */

    /* Scalar tail: r10 = 0..3 remaining elements */
.Ltail:
    testq   %r10, %r10
    jle     .Lstore
    vmovsd  (%rax,%r11), %xmm1      /* L[i*n + j] */
    vmulsd  (%rdx,%r11), %xmm1, %xmm1   /* * x[j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r11
    decq    %r10
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = result */
    addq    %r9, %rax               /* advance to next row: &L[(i+1)*n] */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Louter                 /* loop while i < n */

    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
