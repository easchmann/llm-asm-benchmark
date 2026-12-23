    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* vectorized column limit */

    /* A = (A + u1*v1^T) + u2*v2^T */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.L_A_row:
    cmpq    %rdi, %r14
    jge     .L_A_done

    vbroadcastsd (%rdx,%r14,8), %ymm2
    vbroadcastsd (%r8,%r14,8), %ymm3
    xorl    %eax, %eax

.L_A_vector:
    cmpq    %r15, %rax
    jge     .L_A_tail

    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_A_vector

.L_A_tail:
    cmpq    %rdi, %rax
    jge     .L_A_next_row

    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .L_A_tail

.L_A_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L_A_row

.L_A_done:
    /* x = x + beta*A^T*y, traversing A by rows */
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.L_x_row:
    cmpq    %rdi, %r14
    jge     .L_x_done

    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax

.L_x_vector:
    cmpq    %r15, %rax
    jge     .L_x_tail

    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_x_vector

.L_x_tail:
    cmpq    %rdi, %rax
    jge     .L_x_next_row

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .L_x_tail

.L_x_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L_x_row

.L_x_done:
    /* x = x + z */
    xorl    %eax, %eax

.L_z_vector:
    cmpq    %r15, %rax
    jge     .L_z_tail

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_z_vector

.L_z_tail:
    cmpq    %rdi, %rax
    jge     .L_z_done

    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .L_z_tail

.L_z_done:
    /* w = w + alpha*A*x */
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.L_w_row:
    cmpq    %rdi, %r14
    jge     .L_w_done

    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.L_dot_vector:
    cmpq    %r15, %rax
    jge     .L_dot_reduce

    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .L_dot_vector

.L_dot_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.L_dot_tail:
    cmpq    %rdi, %rax
    jge     .L_dot_done

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .L_dot_tail

.L_dot_done:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L_w_row

.L_w_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
