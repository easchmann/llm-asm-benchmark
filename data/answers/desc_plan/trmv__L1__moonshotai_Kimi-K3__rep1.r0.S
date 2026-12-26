/* trmv.S — lower-triangular matrix-vector product
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *   for each row i:  y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * System V AMD64 ABI:  n = rdi, L = rsi, x = rdx, y = rcx.
 *
 * Implementation: row-oriented dot products (all reads contiguous).
 * AVX2, 256-bit ymm registers, 4 doubles per vector.  No FMA, no
 * AVX-512, no function calls.  Leftover row elements (m & 3) are
 * handled with vmaskmovpd so nothing past element i of a row (or
 * past the end of x / of L) is ever touched.  All loads/stores are
 * unaligned forms; no alignment is assumed.
 *
 * Register use:
 *   rdi = n (unchanged)          rbx = m4 = m & -4   (saved/restored)
 *   rsi = L base (unchanged)     rax = j, then r = m & 3
 *   rdx = x base (unchanged)     ymm0 = row accumulator
 *   rcx = y base (unchanged)     ymm1/ymm2 = load temps
 *   r8  = current row pointer    ymm3 = tail mask
 *   r9  = i                      ymm4 = constant {0,1,2,3}
 *   r10 = 8*n (row stride)       xmm1 = reduction scratch
 *   r11 = m = i+1 (row length)
 */
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    pushq   %rbx                        /* lone callee-saved register used */

    leaq    (,%rdi,8), %r10             /* r10 = row stride = 8*n bytes    */
    movq    %rsi, %r8                   /* r8  = &L[0][0], advances by r10 */
    xorl    %r9d, %r9d                  /* r9  = i = 0                     */
    vmovdqa .LC0(%rip), %ymm4           /* ymm4 = {0,1,2,3} lane indices   */

    /* n >= 1 is guaranteed, so the outer loop is bottom-tested. */
    .p2align 4
.Lrow:
    leaq    1(%r9), %r11                /* r11 = m = i+1 (row length)      */
    movq    %r11, %rbx
    andq    $-4, %rbx                   /* rbx = m4 (full 4-blocks count)  */
    vxorpd  %ymm0, %ymm0, %ymm0         /* accumulator = 0                 */
    xorl    %eax, %eax                  /* j = 0                           */

    testq   %rbx, %rbx
    je      .Ltail                      /* rows with m < 4: tail only      */

    /* ---- main loop: full 4-double blocks, j in [0, m4) ---- */
    .p2align 4
.Lmain:
    vmovupd (%r8,%rax,8), %ymm1         /* L[i][j..j+3]                    */
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1 /* * x[j..j+3]                     */
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lmain

    /* ---- masked tail: r = m & 3 leftover elements ---- */
.Ltail:
    movl    %r11d, %eax
    andl    $3, %eax                    /* r (32-bit op zero-extends rax)  */
    je      .Lreduce                    /* nothing left when m % 4 == 0    */

    /* lane k becomes all-ones iff r > k: exactly r active lanes */
    vmovd   %eax, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpcmpgtq %ymm4, %ymm3, %ymm3

    /* masked loads: off lanes are fault-suppressed and read as 0.0 */
    vmaskmovpd (%r8,%rbx,8), %ymm3, %ymm1   /* L[i][m4..m-1]              */
    vmaskmovpd (%rdx,%rbx,8), %ymm3, %ymm2  /* x[m4..m-1]                 */
    vmulpd  %ymm2, %ymm1, %ymm1         /* off lanes: 0.0*0.0 = +0.0       */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* ---- horizontal reduction of ymm0 -> scalar, store y[i] ---- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9,8)         /* y[i]                            */

    addq    %r10, %r8                   /* next row: &L[i+1][0]            */
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   trmv, .-trmv

    .section .rodata.cst32,"aM",@progbits,32
    .align 32
.LC0:
    .quad   0
    .quad   1
    .quad   2
    .quad   3

    .section .note.GNU-stack,"",@progbits
