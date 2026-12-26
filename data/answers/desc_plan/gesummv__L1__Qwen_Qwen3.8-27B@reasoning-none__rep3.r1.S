/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V x86-64 calling convention:
 *   %rdi  = n
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rsi  = A
 *   %rdx  = B
 *   %rcx  = tmp
 *   %r8   = x
 *   %r9   = y
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument mapping:
    # %rdi: n
    # %xmm0: alpha
    # %xmm1: beta
    # %rsi: A
    # %rdx: B
    # %rcx: tmp
    # %r8: x
    # %r9: y

    movq    %rdi, %r12    # n
    movq    %r8, %r14     # base_x
    movq    %rcx, %r11    # tmp_ptr
    movq    %rdx, %rcx    # B_ptr
    movq    %rsi, %rax    # A_ptr
    movq    %r9, %rbx     # y_ptr

    movq    %r12, %r13
    salq    $3, %r13      # stride_bytes

    movq    %r12, %r15    # outer_loop_counter

    movsd   %xmm0, %xmm2  # alpha
    movsd   %xmm1, %xmm3  # beta

.outer_loop:
    movq    %r14, %r9     # x_ptr
    movq    %r12, %r8     # inner_loop_counter
    xorpd   %xmm4, %xmm4  # acc_A
    xorpd   %xmm5, %xmm5  # acc_B

    # Inner Vector Loop (2 doubles per iteration)
    cmpq    $2, %r8
    jb      .inner_tail

.inner_loop:
    movupd  (%r9), %xmm0
    movupd  (%rax), %xmm1
    movupd  (%rcx), %xmm6
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm6
    addpd   %xmm1, %xmm4
    addpd   %xmm6, %xmm5
    addq    $16, %r9
    addq    $16, %rax
    addq    $16, %rcx
    subq    $2, %r8
    cmpq    $2, %r8
    jae     .inner_loop

.inner_tail:
    cmpq    $1, %r8
    jne     .inner_done

    # Scalar tail (1 element)
    movsd   (%r9), %xmm0
    movsd   (%rax), %xmm1
    movsd   (%rcx), %xmm6
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm6
    addsd   %xmm1, %xmm4
    addsd   %xmm6, %xmm5

.inner_done:
    # Horizontal reduction
    movhlps %xmm4, %xmm7
    addsd   %xmm7, %xmm4
    movhlps %xmm5, %xmm7
    addsd   %xmm7, %xmm5

    # tmp[i] = dot_A
    movsd   %xmm4, (%r11)

    # y[i] = alpha * dot_A + beta * dot_B
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4

    movsd   %xmm4, (%rbx)

    # Advance outer loop pointers
    addq    %r13, %rax
    addq    %r13, %rcx
    addq    %r13, %r11
    addq    %r13, %rbx

    decq    %r15
    jnz     .outer_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gesummv, .-gesummv
