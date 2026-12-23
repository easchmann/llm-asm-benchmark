/* trmv: y = L * x, L is n x n lower triangular, row-major.
   Calling convention: System V AMD64
     rdi = n, rsi = L, rdx = x, rcx = y
   Uses AVX (256-bit) only, no calls, nothing saved on the stack. */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        xorq    %r8, %r8                /* r8 = i = 0                 */

        .p2align 4
.Lrow:
        cmpq    %rdi, %r8               /* if (i == n) done           */
        jae     .Ldone

        /* number of valid entries in this row: i + 1 */
        leaq    1(%r8), %r10            /* r10 = i + 1                */
        movq    %r10, %r11              /* r11 = (i + 1) & ~3         */
        andq    $-4, %r11

        vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator = 0     */
        xorq    %r9, %r9                /* r9 = j = 0                 */

        .p2align 4
.Lvec:
        cmpq    %r11, %r9               /* while (j < r11)            */
        jae     .Lreduce
        vmovupd (%rsi,%r9,8), %ymm1     /* L[i][j .. j+3]             */
        vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r9
        jmp     .Lvec

.Lreduce:
        /* horizontal reduction of ymm0 into xmm0[0] */
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = lanes 2,3           */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [l0+l2, l1+l3]             */
        vhaddpd %xmm0, %xmm0, %xmm0     /* [sum, sum]                 */

        .p2align 4
.Lsca:
        cmpq    %r10, %r9               /* while (j <= i)             */
        jae     .Lstore
        vmovsd  (%rsi,%r9,8), %xmm1     /* L[i][j]                    */
        vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %r9
        jmp     .Lsca

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = sum                 */

        leaq    (%rsi,%rdi,8), %rsi     /* row pointer += 8*n bytes   */
        addq    $1, %r8                 /* ++i                        */
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
