.text
.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack arguments, adjusted for the five pushes.
    movq    48(%rsp), %r10          # w
    movq    56(%rsp), %r11          # x
    movq    64(%rsp), %rbx          # y
    movq    72(%rsp), %r12          # z

    # Number of columns handled by each four-wide vector loop.
    movq    %rdi, %r15
    andq    $-4, %r15

    #
    # A[i][j] = (A[i][j] + u1[i] * v1[j]) + u2[i] * v2[j]
    #
    movq    %rsi, %r13              # Current row of A
    xorl    %r14d, %r14d            # i = 0

.Lgemver_update_A_row:
    cmpq    %rdi, %r14
    jae     .Lgemver_update_A_done

    vbroadcastsd (%rdx,%r14,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm3    # u2[i]
    xorl    %eax, %eax                  # j = 0

.Lgemver_update_A_vector:
    cmpq    %r15, %rax
    jae     .Lgemver_update_A_scalar

    vmovupd (%rcx,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5

    vmovupd (%r9,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lgemver_update_A_vector

.Lgemver_update_A_scalar:
    cmpq    %rdi, %rax
    jae     .Lgemver_update_A_next_row

    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5

    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)

    incq    %rax
    jmp     .Lgemver_update_A_scalar

.Lgemver_update_A_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lgemver_update_A_row

.Lgemver_update_A_done:

    #
    # Accumulate beta * A^T * y into x, one updated row of A at a time.
    # For row r, t = beta * y[r], then x[c] += t * A[r][c].
    #
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Lgemver_aty_row:
    cmpq    %rdi, %r14
    jae     .Lgemver_aty_done

    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2           # t = beta * y[r]
    xorl    %eax, %eax

.Lgemver_aty_vector:
    cmpq    %r15, %rax
    jae     .Lgemver_aty_scalar

    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lgemver_aty_vector

.Lgemver_aty_scalar:
    cmpq    %rdi, %rax
    jae     .Lgemver_aty_next_row

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .Lgemver_aty_scalar

.Lgemver_aty_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lgemver_aty_row

.Lgemver_aty_done:

    #
    # x[i] += z[i]
    #
    xorl    %eax, %eax

.Lgemver_add_z_vector:
    cmpq    %r15, %rax
    jae     .Lgemver_add_z_scalar

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lgemver_add_z_vector

.Lgemver_add_z_scalar:
    cmpq    %rdi, %rax
    jae     .Lgemver_add_z_done

    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  (%r12,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .Lgemver_add_z_scalar

.Lgemver_add_z_done:

    #
    # w[i] += alpha * dot(A[i][:], x)
    #
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Lgemver_ax_row:
    cmpq    %rdi, %r14
    jae     .Lgemver_ax_done

    vxorpd  %ymm2, %ymm2, %ymm2         # Four-lane dot accumulator
    xorl    %eax, %eax

.Lgemver_ax_vector:
    cmpq    %r15, %rax
    jae     .Lgemver_ax_reduce

    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lgemver_ax_vector

.Lgemver_ax_reduce:
    # Sum the four accumulator lanes into the low element of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lgemver_ax_scalar:
    cmpq    %rdi, %rax
    jae     .Lgemver_ax_finish_row

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lgemver_ax_scalar

.Lgemver_ax_finish_row:
    vmulsd  %xmm0, %xmm2, %xmm2        # alpha * dot product
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lgemver_ax_row

.Lgemver_ax_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
