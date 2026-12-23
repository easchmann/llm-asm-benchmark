    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load the stack-passed pointer arguments. */
    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* n rounded down to a multiple of 4 */

    /*
     * Step 1:
     * A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Lupdate_row:
    cmpq    %rdi, %r14
    jae     .Lupdate_done

    vbroadcastsd (%rdx,%r14,8), %ymm2
    vbroadcastsd (%r8,%r14,8), %ymm3
    xorl    %eax, %eax

.Lupdate_vector:
    cmpq    %r15, %rax
    jae     .Lupdate_scalar

    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lupdate_vector

.Lupdate_scalar:
    cmpq    %rdi, %rax
    jae     .Lupdate_next_row

    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)

    incq    %rax
    jmp     .Lupdate_scalar

.Lupdate_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lupdate_row

.Lupdate_done:
    /*
     * Step 2:
     * Process updated A one row at a time.  For row r, add
     * (beta * y[r]) * A[r][c] to x[c].
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Ltranspose_row:
    cmpq    %rdi, %r14
    jae     .Ltranspose_done

    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm3
    xorl    %eax, %eax

.Ltranspose_vector:
    cmpq    %r15, %rax
    jae     .Ltranspose_scalar

    vmovupd (%r11,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Ltranspose_vector

.Ltranspose_scalar:
    cmpq    %rdi, %rax
    jae     .Ltranspose_next_row

    vmovsd  (%r11,%rax,8), %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .Ltranspose_scalar

.Ltranspose_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Ltranspose_row

.Ltranspose_done:
    /* Step 3: x[i] += z[i]. */
    xorl    %eax, %eax

.Ladd_z_vector:
    cmpq    %r15, %rax
    jae     .Ladd_z_scalar

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Ladd_z_vector

.Ladd_z_scalar:
    cmpq    %rdi, %rax
    jae     .Ladd_z_done

    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  (%r12,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .Ladd_z_scalar

.Ladd_z_done:
    /*
     * Step 4:
     * w[i] += alpha * dot(A[i][:], x)
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Lproduct_row:
    cmpq    %rdi, %r14
    jae     .Lproduct_done

    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax

.Lproduct_vector:
    cmpq    %r15, %rax
    jae     .Lproduct_reduce

    vmovupd (%r13,%rax,8), %ymm5
    vmovupd (%r11,%rax,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $4, %rax
    jmp     .Lproduct_vector

.Lproduct_reduce:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.Lproduct_scalar:
    cmpq    %rdi, %rax
    jae     .Lproduct_store

    vmovsd  (%r13,%rax,8), %xmm5
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    incq    %rax
    jmp     .Lproduct_scalar

.Lproduct_store:
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  (%r10,%r14,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lproduct_row

.Lproduct_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
