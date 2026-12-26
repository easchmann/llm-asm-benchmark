/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V x86-64 calling convention (x86-64 Linux):
 *   %rdi  = n
 *   %rsi  = alpha (double)
 *   %rdx  = beta  (double)
 *   %rcx  = A
 *   %r8   = B
 *   %r9   = tmp
 *   [%rsp+8]  = x
 *   [%rsp+16] = y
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

    # Load stack arguments
    movq    8(%rsp), %rax       # x  (into %rax temporarily, then to %r14)
    movq    16(%rsp), %r10      # y

    # Set up persistent values
    movq    %rdi, %r12          # n
    leaq    0(, %rdi, 8), %r13  # stride_bytes = n * 8
    movq    %rax, %r14          # base_x
    movq    %r10, %rbx          # y_ptr (current row)

    # Pointer registers for current row
    movq    %rcx, %r11          # A_ptr
    movq    %r8, %rcx           # B_ptr (reusing %rcx; original %rcx was A)
    movq    %r9, %r15           # tmp_ptr

    # alpha and beta into XMM registers
    movsd   %rsi, %xmm2         # alpha
    movsd   %rdx, %xmm3         # beta

    # Outer loop counter
    movq    %r12, %r10          # outer_loop_count = n

.outer_loop:
    # Initialize inner loop
    movq    %r14, %rax          # x_ptr = base_x
    movq    %r12, %r8           # inner_loop_count = n
    xorpd   %xmm4, %xmm4        # acc_A = 0
    xorpd   %xmm5, %xmm5        # acc_B = 0

    # Inner vector loop (2 doubles per iteration)
    cmpq    $2, %r8
    jb      .inner_tail

.inner_loop:
    movupd  (%rax), %xmm0       # x[2j], x[2j+1]
    movupd  (%r11), %xmm1       # A row
    movupd  (%rcx), %xmm6       # B row
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm6
    addpd   %xmm1, %xmm4
    addpd   %xmm6, %xmm5
    addq    $16, %rax
    addq    $16, %r11
    addq    $16, %rcx
    subq    $2, %r8
    cmpq    $2, %r8
    jae     .inner_loop

.inner_tail:
    # Scalar tail: handle one remaining element if n was odd
    testq   %r8, %r8
    jz      .inner_done

    # %r8 == 1 here
    movsd   (%rax), %xmm0       # x[j]
    movsd   (%r11), %xmm1       # A[i][j]
    movsd   (%rcx), %xmm6       # B[i][j]
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm6
    addsd   %xmm1, %xmm4
    addsd   %xmm6, %xmm5

.inner_done:
    # Horizontal reduction for acc_A
    movhlps %xmm4, %xmm7
    addsd   %xmm7, %xmm4        # dot_A in low double of %xmm4

    # Horizontal reduction for acc_B
    movhlps %xmm5, %xmm7
    addsd   %xmm7, %xmm5        # dot_B in low double of %xmm5

    # tmp[i] = dot_A
    movsd   %xmm4, (%r15)

    # y[i] = alpha * dot_A + beta * dot_B
    movsd   %xmm4, %xmm7
    mulsd   %xmm2, %xmm7        # alpha * dot_A
    mulsd   %xmm3, %xmm5        # beta * dot_B
    addsd   %xmm5, %xmm7        # sum

    movsd   %xmm7, (%rbx)       # y[i]

    # Advance to next row
    addq    %r13, %r11          # A_ptr += stride
    addq    %r13, %rcx          # B_ptr += stride
    addq    %r13, %r15          # tmp_ptr += stride
    addq    %r13, %rbx          # y_ptr += stride

    decq    %r10
    jnz     .outer_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gesummv, .-gesummv
