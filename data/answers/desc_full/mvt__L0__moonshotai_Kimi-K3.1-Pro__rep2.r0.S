    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    pushq   %rbx
    pushq   %r12

    /* rbx = row stride in bytes, r12 = n rounded down to a multiple of 4. */
    leaq    0(,%rdi,8), %rbx
    movq    %rdi, %r12
    andq    $-4, %r12

    /*
     * Process one row of A at a time. In addition to forming the dot
     * product for x1[row], update x2 with:
     *
     *     x2[col] += A[row,col] * y_2[row]
     *
     * Thus each x2 element still receives its contributions in increasing
     * row order, while both computations share the stream through A.
     */
    movq    %r9, %rax              /* current row of A */
    xorl    %r10d, %r10d           /* row */

.Lrow_loop:
    vbroadcastsd (%r8,%r10,8), %ymm5
    vxorpd  %ymm0, %ymm0, %ymm0    /* four partial x1 sums */
    xorl    %r11d, %r11d           /* col */

.Lvector_loop:
    cmpq    %r12, %r11
    jae     .Lreduce_x1

    vmovupd (%rax,%r11,8), %ymm1   /* A[row,col .. col+3] */
    vmovupd (%rcx,%r11,8), %ymm2   /* y_1[col .. col+3] */

    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd (%rdx,%r11,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce_x1:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %rdi, %r11
    jae     .Lfinish_row

    vmovsd  (%rax,%r11,8), %xmm1

    vmovsd  (%rcx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_tail

.Lfinish_row:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    addq    %rbx, %rax
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
