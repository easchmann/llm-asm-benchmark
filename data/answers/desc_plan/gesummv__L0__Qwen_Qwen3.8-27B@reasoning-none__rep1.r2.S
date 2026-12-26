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
    movq    %rax, %r10        # save stride in r10

    # Outer loop counter
    xorq    %r11, %r11        # r11 = i = 0

outer_loop:
    # Zero accumulators for inner loop
    # xmm4 = tmp accumulator (low 64 bits)
    # xmm5 = y accumulator (low 64 bits)
    xorps   %xmm4, %xmm4      # tmp sum = 0
    xorps   %xmm5, %xmm5      # y sum = 0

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

    # Multiply: xmm1 = [A[j]*x[j], A[j+1]*x[j+1]]
    #           xmm2 = [B[j]*x[j], B[j+1]*x[j+1]]
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2

    # For tmp: accumulate both lanes into xmm4
    # Add low lane
    movhlps %xmm1, %xmm3      # xmm3 = high lane of xmm1
    addsd   %xmm1, %xmm4      # xmm4 += A[j]*x[j]
    addsd   %xmm3, %xmm4      # xmm4 += A[j+1]*x[j+1]

    # For y: accumulate both lanes into xmm5
    movhlps %xmm2, %xmm3      # xmm3 = high lane of xmm2
    addsd   %xmm2, %xmm5      # xmm5 += B[j]*x[j]
    addsd   %xmm3, %xmm5      # xmm5 += B[j+1]*x[j+1]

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

    mulsd   %xmm0, %xmm1      # xmm1 = A[j] * x[j]
    mulsd   %xmm0, %xmm2      # xmm2 = B[j] * x[j]

    addsd   %xmm1, %xmm4      # tmp += A[j]*x[j]
    addsd   %xmm2, %xmm5      # y += B[j]*x[j]

inner_done:
    # xmm4 contains tmp[i]
    # xmm5 contains y[i] (partial sum from B*x)
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movapd  %xmm8, %xmm0      # xmm0 = alpha
    mulsd   %xmm4, %xmm0      # xmm0 = alpha * tmp[i]

    movapd  %xmm9, %xmm1      # xmm1 = beta
    mulsd   %xmm5, %xmm1      # xmm1 = beta * y[i]_sum

    addsd   %xmm1, %xmm0      # xmm0 = alpha*tmp + beta*y

    # Store to y[i]
    movq    %r11, %rax
    salq    $3, %rax
    movsd   %xmm0, (%r13, %rax)

    # Advance to next row
    incq    %r11
    addq    %r10, %r14
    addq    %r10, %r15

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
