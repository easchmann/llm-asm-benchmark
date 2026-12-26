        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n rounded down to a multiple of 4 */
        xorl    %r10d, %r10d            /* i = 0 */

.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2     /* A row sum */
        vxorpd  %ymm3, %ymm3, %ymm3     /* B row sum */
        xorl    %r11d, %r11d            /* j = 0 */

        testq   %rax, %rax
        je      .Lreduce

.Lvector_loop:
        vmovupd (%r8,%r11,8), %ymm4     /* x[j..j+3] */

        vmovupd (%rsi,%r11,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmovupd (%rdx,%r11,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvector_loop

.Lreduce:
        /* Reduce the four lanes of the A accumulator. */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        /* Reduce the four lanes of the B accumulator. */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

.Lscalar_loop:
        cmpq    %rdi, %r11
        jge     .Lfinish_row

        vmovsd  (%r8,%r11,8), %xmm4

        vmovsd  (%rsi,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        vmovsd  (%rdx,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        incq    %r11
        jmp     .Lscalar_loop

.Lfinish_row:
        vmovsd  %xmm2, (%rcx,%r10,8)    /* tmp[i] = A row sum */

        vmulsd  %xmm2, %xmm0, %xmm2     /* alpha * tmp[i] */
        vmulsd  %xmm3, %xmm1, %xmm3     /* beta * B row sum */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r10,8)     /* y[i] */

        leaq    (%rsi,%rdi,8), %rsi     /* Advance to the next A row. */
        leaq    (%rdx,%rdi,8), %rdx     /* Advance to the next B row. */
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow_loop

        vzeroupper
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
