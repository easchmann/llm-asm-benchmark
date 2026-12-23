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
     * Step 1: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j].
     * rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2.
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Lupdate_A_row:
    cmpq    %rdi, %r14
    jge     .Lupdate_x_init

    vbroadcastsd (%rdx,%r14,8), %ymm3
    vbroadcastsd (%r8,%r14,8), %ymm4
    xorl    %eax, %eax

.Lupdate_A_vector:
    cmpq    %r15, %rax
    jae     .Lupdate_A_tail

    vmovupd (%r13,%rax,8), %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5

    vmovupd (%r9,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lupdate_A_vector

.Lupdate_A_tail:
    cmpq    %rdi, %rax
    jae     .Lupdate_A_next_row

    vmovsd  (%r13,%rax,8), %xmm5
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    vmovsd  (%r9,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)

    incq    %rax
    jmp     .Lupdate_A_tail

.Lupdate_A_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lupdate_A_row

    /*
     * Step 2: x[c] += beta * y[r] * A[r][c].
     * Iterating over rows of A implements multiplication by A^T.
     */
.Lupdate_x_init:
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Lupdate_x_row:
    cmpq    %rdi, %r14
    jge     .Ladd_z_init

    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm7
    xorl    %eax, %eax

.Lupdate_x_vector:
    cmpq    %r15, %rax
    jae     .Lupdate_x_tail

    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lupdate_x_vector

.Lupdate_x_tail:
    cmpq    %rdi, %rax
    jae     .Lupdate_x_next_row

    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)

    incq    %rax
    jmp     .Lupdate_x_tail

.Lupdate_x_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lupdate_x_row

    /* Step 3: x += z. */
.Ladd_z_init:
    xorl    %eax, %eax

.Ladd_z_vector:
    cmpq    %r15, %rax
    jae     .Ladd_z_tail

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Ladd_z_vector

.Ladd_z_tail:
    cmpq    %rdi, %rax
    jae     .Lupdate_w_init

    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .Ladd_z_tail

    /* Step 4: w[i] += alpha * dot(A[i][:], x). */
.Lupdate_w_init:
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.Lupdate_w_row:
    cmpq    %rdi, %r14
    jge     .Lgemver_done

    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.Ldot_vector:
    cmpq    %r15, %rax
    jae     .Ldot_reduce

    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Ldot_tail:
    cmpq    %rdi, %rax
    jae     .Ldot_finish

    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Ldot_tail

.Ldot_finish:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lupdate_w_row

.Lgemver_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
