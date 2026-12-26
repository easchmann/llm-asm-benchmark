/* gesummv - x86-64 AVX2 implementation
 * y = alpha * A * x + beta * B * x
 *
 * System V calling convention:
 *   %rdi = n
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rsi = A
 *   %rdx = B
 *   %rcx = tmp
 *   %r8  = x
 *   %r9  = y
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbp
    pushq   %rbx

    # Save callee-saved XMM registers (xmm6, xmm7)
    movsd   %xmm6, 8(%rsp)
    movsd   %xmm7, 16(%rsp)

    # Move arguments to callee-saved registers
    movq    %rdi, %r12                # n
    movsd   %xmm0, %xmm6              # alpha
    movsd   %xmm1, %xmm7              # beta
    movq    %rsi, %r11                # A_base
    movq    %rdx, %r10                # B_base
    movq    %rcx, %rbp                # tmp_ptr (will increment)
    movq    %r8,  %r15                # x_base
    movq    %r9,  %rbx                # y_ptr (will increment)

    # Check if n < 1 (should not happen per spec, but safe)
    cmpq    $1, %r12
    jb      .Lexit

    movq    $0, %r13                  # i = 0

.Louter:
    cmpq    %r13, %r12
    jae     .Lexit

    # Calculate offset = i * n * 8
    movq    %r13, %rax
    imulq   %r12, %rax                # rax = i * n
    shlq    $3, %rax                  # rax = i * n * 8

    # Calculate current row pointers
    leaq    (%r11,%rax), %r14         # A_row_ptr
    leaq    (%r10,%rax), %rcx         # B_row_ptr
    movq    %r15, %r8                 # x_row_ptr

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2       # acc_a (vector)
    vxorpd  %ymm3, %ymm3, %ymm3       # acc_b (vector)
    vxorpd  %xmm4, %xmm4, %xmm4       # scalar_acc_a
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar_acc_b

    movq    %r12, %rax                # j = n (remaining elements)

.Linner_vec:
    cmpq    $4, %rax
    jb      .Linner_scalar

    subq    $4, %rax

    # Load x[0..3]
    vmovupd (%r8), %ymm1
    addq    $32, %r8

    # Process A
    vmovupd (%r14), %ymm0
    addq    $32, %r14
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # Process B
    vmovupd (%rcx), %ymm0
    addq    $32, %rcx
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    jmp     .Linner_vec

.Linner_scalar:
    test    %rax, %rax
    je      .Lfinalize

.Linner_scalar_loop:
    decq    %rax

    # Load x[j]
    movsd   (%r8), %xmm1
    addq    $8, %r8

    # Load A[j] and multiply
    movsd   (%r14), %xmm0
    addq    $8, %r14
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    # Load B[j] and multiply
    movsd   (%rcx), %xmm0
    addq    $8, %rcx
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5

    test    %rax, %rax
    jnz     .Linner_scalar_loop

.Lfinalize:
    # Reduce acc_a (ymm2) to scalar
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $0, %ymm2, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0       # total_a in xmm0

    # Reduce acc_b (ymm3) to scalar
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vextractf128 $0, %ymm3, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1       # total_b in xmm1

    # tmp[i] = total_a
    movsd   %xmm0, (%rbp)
    addq    $8, %rbp

    # y[i] = alpha * total_a + beta * total_b
    vmulsd  %xmm6, %xmm0, %xmm0       # alpha * total_a
    vmulsd  %xmm7, %xmm1, %xmm1       # beta * total_b
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx

    # Increment outer counter
    addq    $1, %r13
    jmp     .Louter

.Lexit:
    # Restore callee-saved XMM
    movsd   8(%rsp), %xmm6
    movsd   16(%rsp), %xmm7

    # Restore callee-saved GP registers
    popq    %rbx
    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size gesummv, .-gesummv
