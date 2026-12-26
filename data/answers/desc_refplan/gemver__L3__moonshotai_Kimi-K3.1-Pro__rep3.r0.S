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
    andq    $-4, %r15               /* n rounded down to a multiple of 4 */

    /*
     * A[i][j] = (A[i][j] + u1[i] * v1[j]) + u2[i] * v2[j]
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.L_update_a_row:
    cmpq    %rdi, %r14
    jge     .L_update_a_done

    vbroadcastsd (%rdx,%r14,8), %ymm2
    vbroadcastsd (%r8,%r14,8), %ymm3
    xorl    %eax, %eax

.L_update_a_vector:
    cmpq    %r15, %rax
    jge     .L_update_a_tail

    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .L_update_a_vector

.L_update_a_tail:
    cmpq    %rdi, %rax
    jge     .L_update_a_next_row

    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)

    incq    %rax
    jmp     .L_update_a_tail

.L_update_a_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L_update_a_row

.L_update_a_done:
    /*
     * Process A one row at a time:
     * x[c] += (beta * y[r]) * A[r][c].
     * Together, the rows form x += beta * A^T * y.
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.L_aty_row:
    cmpq    %rdi, %r14
    jge     .L_aty_done

    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax

.L_aty_vector:
    cmpq    %r15, %rax
    jge     .L_aty_tail

    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vmovupd (%r11,%rax,8), %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_aty_vector

.L_aty_tail:
    cmpq    %rdi, %rax
    jge     .L_aty_next_row

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .L_aty_tail

.L_aty_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L_aty_row

.L_aty_done:
    /* x[i] += z[i] */
    xorl    %eax, %eax
.L_add_z_vector:
    cmpq    %r15, %rax
    jge     .L_add_z_tail

    vmovupd (%r11,%rax,8), %ymm2
    vaddpd  (%r12,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_add_z_vector

.L_add_z_tail:
    cmpq    %rdi, %rax
    jge     .L_add_z_done

    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  (%r12,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .L_add_z_tail

.L_add_z_done:
    /* w[i] += alpha * dot(A[i][:], x) */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.L_ax_row:
    cmpq    %rdi, %r14
    jge     .L_ax_done

    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.L_ax_vector:
    cmpq    %r15, %rax
    jge     .L_ax_reduce

    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .L_ax_vector

.L_ax_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.L_ax_tail:
    cmpq    %rdi, %rax
    jge     .L_ax_store

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .L_ax_tail

.L_ax_store:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L_ax_row

.L_ax_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
