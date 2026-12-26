    .globl gesummv
    .text
    .p2align 4

gesummv:
    # System V AMD64 ABI:
    # rdi  = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta  (double)
    # rsi  = A (const double *)
    # rdx  = B (const double *)
    # rcx  = tmp (double *)
    # r8   = x (const double *)
    # r9   = y (double *)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save pointers and n
    movq    %rdi, %rbx        # rbx = n
    movq    %r8,  %r12        # r12 = x
    movq    %r9,  %r13        # r13 = y
    movq    %rsi, %r14        # r14 = A (row pointer)
    movq    %rdx, %r15        # r15 = B (row pointer)

    # Save alpha and beta in callee-saved XMM registers
    movapd  %xmm0, %xmm8      # xmm8 = alpha
    movapd  %xmm1, %xmm9      # xmm9 = beta

    # Compute row stride: n * 8 bytes
    movq    %rbx, %rax
    salq    $3, %rax          # rax = n * 8

    # Outer loop counter
    xorq    %r11, %r11        # r11 = i = 0

outer_loop:
    # Zero accumulators for inner loop
    xorps   %xmm4, %xmm4      # tmp_even
    xorps   %xmm5, %xmm5      # tmp_odd
    xorps   %xmm6, %xmm6      # y_even
    xorps   %xmm7, %xmm7      # y_odd

    xorq    %rcx, %rcx        # rcx = j = 0

    # Precompute n-1 for vector loop condition
    movq    %rbx, %rax
    decq    %rax              # rax = n - 1

inner_vec_loop:
    cmpq    %rcx, %rax
    jge     inner_scalar_tail

    # Load x[j], x[j+1]
    movapd  (%r12, %rcx, 8), %xmm0
    # Load A[j], A[j+1]
    movapd  (%r14, %rcx, 8), %xmm1
    # Load B[j], B[j+1]
    movapd  (%r15, %rcx, 8), %xmm2

    # Multiply
    mulpd   %xmm0, %xmm1      # xmm1 = [A[j]*x[j], A[j+1]*x[j+1]]
    mulpd   %xmm0, %xmm2      # xmm2 = [B[j]*x[j], B[j+1]*x[j+1]]

    # Accumulate even (low lane)
    addsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm6

    # Accumulate odd (high lane) - extract high to low
    movhlps %xmm1, %xmm1
    addsd   %xmm1, %xmm5
    movhlps %xmm2, %xmm2
    addsd   %xmm2, %xmm7

    addq    $2, %rcx
    jmp     inner_vec_loop

inner_scalar_tail:
    cmpq    %rcx, %rbx
    jge     inner_done

    # Load x[j]
    movsd   (%r12, %rcx, 8), %xmm0
    # Load A[j]
    movsd   (%r14, %rcx, 8), %xmm1
    # Load B[j]
    movsd   (%r15, %rcx, 8), %xmm2

    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm2

    # Check parity of j
    testq   $1, %rcx
    je      tail_even

    # Odd: add to odd accumulators
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm7
    jmp     inner_done

tail_even:
    addsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm6

inner_done:
    # Combine even and odd accumulators
    addsd   %xmm5, %xmm4      # xmm4 = total tmp sum
    addsd   %xmm7, %xmm6      # xmm6 = total y sum

    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movapd  %xmm8, %xmm0      # xmm0 = alpha
    mulsd   %xmm4, %xmm0      # xmm0 = alpha * tmp

    movapd  %xmm9, %xmm1      # xmm1 = beta
    mulsd   %xmm6, %xmm1      # xmm1 = beta * y

    addsd   %xmm1, %xmm0      # xmm0 = alpha*tmp + beta*y

    # Store to y[i]
    movq    %r11, %rax
    salq    $3, %rax
    movsd   %xmm0, (%r13, %rax)

    # Advance to next row
    incq    %r11
    movq    %rbx, %rax
    salq    $3, %rax
    addq    %rax, %r14
    addq    %rax, %r15

    cmpq    %rbx, %r11
    jl      outer_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
