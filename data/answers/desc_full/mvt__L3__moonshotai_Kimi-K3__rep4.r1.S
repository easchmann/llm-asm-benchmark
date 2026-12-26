        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */

        movq    %r9, %r11              /* r11 = current row of A */
        leaq    -3(%rdi), %r9          /* vector loop bound: process while j < n-3 */
        xorl    %r10d, %r10d           /* i = 0 */
        testq   %rdi, %rdi
        jle     .Ldone

.Louter_loop:
        vbroadcastsd (%r8,%r10,8), %ymm0   /* y_2[i] in all lanes */
        vxorpd  %ymm1, %ymm1, %ymm1        /* x1 dot-product accumulator */
        xorl    %eax, %eax                 /* j = 0 */

.Lvector_loop:
        cmpq    %r9, %rax
        jge     .Lreduce

        vmovupd (%r11,%rax,8), %ymm2       /* A[i][j..j+3] */
        vmovupd (%rcx,%rax,8), %ymm3       /* y_1[j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1        /* accumulate x1 dot product */

        vmovupd (%rdx,%rax,8), %ymm4       /* x2[j..j+3] */
        vmulpd  %ymm0, %ymm2, %ymm2        /* A[i][j..j+3] * y_2[i] */
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%rax,8)       /* x2[j..j+3] += ... */

        addq    $4, %rax
        jmp     .Lvector_loop

.Lreduce:
        /* Horizontally sum ymm1 into the low lane of xmm1.
           This must happen BEFORE the scalar tail: VEX-encoded scalar
           adds zero bits 255:128 of the destination, which would
           otherwise wipe the lanes 2 and 3 partial sums. */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

.Ltail_loop:
        cmpq    %rdi, %rax
        jge     .Lfinish_row

        vmovsd  (%r11,%rax,8), %xmm2       /* A[i][j] */
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1        /* accumulate x1 dot product (scalar) */

        vmulsd  %xmm0, %xmm2, %xmm2        /* A[i][j] * y_2[i] */
        vaddsd  (%rdx,%rax,8), %xmm2, %xmm3
        vmovsd  %xmm3, (%rdx,%rax,8)       /* x2[j] += ... */

        addq    $1, %rax
        jmp     .Ltail_loop

.Lfinish_row:
        vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%r10,8)       /* x1[i] += dot product */

        addq    $1, %r10
        leaq    (%r11,%rdi,8), %r11        /* advance to next row of A */
        cmpq    %rdi, %r10
        jl      .Louter_loop

.Ldone:
        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
