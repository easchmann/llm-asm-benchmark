/* call-id: 713994 */
/* void trmv(long n, const double *L, const double *x, double *y)
 *   y = L * x,  L lower triangular, row-major n x n
 *   rdi = n, rsi = L, rdx = x, rcx = y
 */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jle     .Lret                   /* n < 1 -> nothing to do */

        movq    %rdi, %r8
        shlq    $3, %r8                 /* r8 = row stride in bytes = n*8 */
        xorq    %r9, %r9                /* r9 = i = 0 */
        movq    $1, %r10                /* r10 = count = i+1 */

        /* rsi is used as the running pointer to row i of L */
.Lrow:
        vxorpd  %xmm0, %xmm0, %xmm0     /* clears ymm0 */
        vxorpd  %xmm1, %xmm1, %xmm1     /* clears ymm1 */
        xorq    %r11, %r11              /* j = 0 */

        /* ---- main loop: 8 doubles per iteration ---- */
        movq    %r10, %rax
        andq    $-8, %rax               /* rax = count & ~7 */
        testq   %rax, %rax
        je      .Ltail4
.Lv8:
        vmovupd (%rsi,%r11,8), %ymm2
        vmovupd 32(%rsi,%r11,8), %ymm3
        vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
        vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %r11
        cmpq    %rax, %r11
        jb      .Lv8

        /* ---- 4 doubles per iteration ---- */
.Ltail4:
        movq    %r10, %rax
        andq    $-4, %rax               /* rax = count & ~3 */
        cmpq    %rax, %r11
        jae     .Lreduce
.Lv4:
        vmovupd (%rsi,%r11,8), %ymm2
        vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lv4

        /* ---- horizontal reduction of ymm0 + ymm1 ---- */
.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0

        /* ---- scalar remainder (0..3 elements) ---- */
        cmpq    %r10, %r11
        jae     .Lstore
.Ls1:
        vmovsd  (%rsi,%r11,8), %xmm2
        vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $1, %r11
        cmpq    %r10, %r11
        jb      .Ls1

.Lstore:
        vmovsd  %xmm0, (%rcx,%r9,8)

        addq    %r8, %rsi               /* next row of L */
        incq    %r9                     /* ++i */
        incq    %r10                    /* ++count */
        cmpq    %rdi, %r9
        jb      .Lrow

        vzeroupper
.Lret:
        ret
        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
