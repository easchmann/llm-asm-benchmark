/*  void trmv(long n, const double *L, const double *x, double *y)
 *
 *  L is n x n row-major: element (i, j) is at L[i*n + j].
 *  Only the lower triangle (j <= i) is used; x, y have n elements.
 *
 *  y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 *  Register usage (System V AMD64):
 *      rdi = n                         rcx = y (base, kept)
 *      rdx = x (base, kept)            r8  = i
 *      r10 = current L row base (&L[i][0], advances by n*8)
 *      rsi = inner L pointer           r11 = inner x pointer (starts at &x[0])
 *      rax = element count (i+1) / tail remainder
 *      r9  = number of 8-element blocks
 *      ymm0/ymm1 = 4-lane accumulators  xmm4 = scalar tail accumulator
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        movq    %rsi, %r10              # r10 = &L[0][0]
        xorl    %r8d, %r8d              # i = 0

        .p2align 4
.Lrow_loop:
        leaq    1(%r8), %rax            # cnt = i + 1
        movq    %r10, %rsi              # &L[i][0]
        movq    %rdx, %r11              # &x[0]   (always the start of x!)
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm4, %xmm4, %xmm4

        movq    %rax, %r9
        shrq    $3, %r9                 # number of 8-element blocks
        jz      .Ltail4

        .p2align 4
.Lv8:
        vmovupd (%rsi), %ymm2           # L[i][j..j+3]
        vmulpd  (%r11), %ymm2, %ymm2    # * x[j..j+3]
        vmovupd 32(%rsi), %ymm3
        vmulpd  32(%r11), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %r11
        decq    %r9
        jnz     .Lv8

.Ltail4:
        andq    $7, %rax                # remainder, 0..7
        testq   $4, %rax
        jz      .Ltail1
        vmovupd (%rsi), %ymm2
        vmulpd  (%r11), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %r11
        andq    $3, %rax

.Ltail1:
        testq   %rax, %rax
        je      .Lreduce
.Ltail1_loop:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%r11), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        addq    $8, %rsi
        addq    $8, %r11
        decq    %rax
        jnz     .Ltail1_loop

.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vshufpd         $1, %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
        vaddsd          %xmm4, %xmm0, %xmm0
        vmovsd          %xmm0, (%rcx,%r8,8)

        leaq    (%r10,%rdi,8), %r10     # next row of L: + n*8
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lrow_loop

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
