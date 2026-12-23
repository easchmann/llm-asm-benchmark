        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Stack arguments after the five pushes. */
        movq    48(%rsp), %r10          /* w */
        movq    56(%rsp), %r11          /* x */
        movq    64(%rsp), %rbx          /* y */
        movq    72(%rsp), %r12          /* z */

        movq    %rdi, %r15
        andq    $-4, %r15               /* n rounded down to a multiple of 4 */

        /*
         * Step 1: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j].
         */
        movq    %rsi, %r13
        xorl    %r14d, %r14d

.LA_row:
        vbroadcastsd (%rdx,%r14,8), %ymm2
        vbroadcastsd (%r8,%r14,8), %ymm3
        xorl    %eax, %eax

.LA_vector_test:
        cmpq    %r15, %rax
        jae     .LA_scalar_test

        vmovupd (%r13,%rax,8), %ymm6
        vmovupd (%rcx,%rax,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd (%r9,%rax,8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)

        addq    $4, %rax
        jmp     .LA_vector_test

.LA_scalar_test:
        cmpq    %rdi, %rax
        jae     .LA_row_done

        vmulsd  (%rcx,%rax,8), %xmm2, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm4
        vmulsd  (%r9,%rax,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)

        incq    %rax
        jmp     .LA_scalar_test

.LA_row_done:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .LA_row

        /*
         * Step 2: x[c] += beta * y[r] * A[r][c], accumulating A^T*y.
         */
        movq    %rsi, %r13
        xorl    %r14d, %r14d

.Lx_row:
        vmulsd  (%rbx,%r14,8), %xmm1, %xmm4
        vbroadcastsd %xmm4, %ymm2
        xorl    %eax, %eax

.Lx_vector_test:
        cmpq    %r15, %rax
        jae     .Lx_scalar_test

        vmovupd (%r13,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd (%r11,%rax,8), %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)

        addq    $4, %rax
        jmp     .Lx_vector_test

.Lx_scalar_test:
        cmpq    %rdi, %rax
        jae     .Lx_row_done

        vmulsd  (%r13,%rax,8), %xmm2, %xmm4
        vaddsd  (%r11,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)

        incq    %rax
        jmp     .Lx_scalar_test

.Lx_row_done:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lx_row

        /*
         * Step 3: x = x + z.
         */
        xorl    %eax, %eax

.Lxz_vector_test:
        cmpq    %r15, %rax
        jae     .Lxz_scalar_test

        vmovupd (%r11,%rax,8), %ymm2
        vaddpd  (%r12,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)

        addq    $4, %rax
        jmp     .Lxz_vector_test

.Lxz_scalar_test:
        cmpq    %rdi, %rax
        jae     .Lw_setup

        vmovsd  (%r11,%rax,8), %xmm2
        vaddsd  (%r12,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)

        incq    %rax
        jmp     .Lxz_scalar_test

        /*
         * Step 4: w[i] += alpha * dot(A[i][:], x).
         */
.Lw_setup:
        movq    %rsi, %r13
        xorl    %r14d, %r14d

.Lw_row:
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %eax, %eax

.Ldot_vector_test:
        cmpq    %r15, %rax
        jae     .Ldot_reduce

        vmovupd (%r13,%rax,8), %ymm2
        vmulpd  (%r11,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

        addq    $4, %rax
        jmp     .Ldot_vector_test

.Ldot_reduce:
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4

.Ldot_scalar_test:
        cmpq    %rdi, %rax
        jae     .Lw_finish

        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  (%r11,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4

        incq    %rax
        jmp     .Ldot_scalar_test

.Lw_finish:
        vmulsd  %xmm0, %xmm4, %xmm4
        vaddsd  (%r10,%r14,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%r14,8)

        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lw_row

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        vzeroupper
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
