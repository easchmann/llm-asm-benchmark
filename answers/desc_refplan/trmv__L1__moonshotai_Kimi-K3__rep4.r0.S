/* trmv: y <- L * x, where L is the lower triangle (incl. diagonal)
   of an n x n row-major matrix.
   void trmv(long n, const double *L, const double *x, double *y)
   rdi = n, rsi = L, rdx = x, rcx = y                       */

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xorl    %r8d, %r8d              /* i = 0 */
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone                  /* while (i < n) */

    leaq    1(%r8), %r10            /* r10 = i + 1            */
    movq    %r10, %r11
    andq    $-4, %r11               /* r11 = (i + 1) & -4     */

    vxorpd  %ymm0, %ymm0, %ymm0     /* four-lane accumulator  */
    xorl    %r9d, %r9d              /* j = 0 */

    /* vector part: j in [0, r11), four doubles per step;
       never reads past column r11-1 <= i                     */
.Lvec:
    cmpq    %r11, %r9
    jge     .Lvec_end
    vmovupd (%rsi,%r9,8), %ymm1     /* L[i][j..j+3]           */
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec
.Lvec_end:

    /* horizontal sum of ymm0 into the low double of xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar part: j in [r11, i]  (j == r11 on entry) */
.Lscal:
    cmpq    %r10, %r9
    jge     .Lscal_end
    vmovsd  (%rsi,%r9,8), %xmm1     /* L[i][j]                */
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscal
.Lscal_end:

    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = sum             */
    leaq    (%rsi,%rdi,8), %rsi     /* next row of L: += 8*n  */
    incq    %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
