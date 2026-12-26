# axpy: y[i] = a * x[i] + y[i] for i in 0..n-1
# System V x86-64 calling convention:
#   %rdi = n (long)
#   %xmm0 = a (double)
#   %rsi = x (const double*)
#   %rdx = y (double*)

    .text
    .globl axpy
    .type axpy, @function
    .p2align 4

axpy:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = n
    # %rsi = x (const double*)
    # %rdx = y (double*)
    # %xmm0 = a (double)

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x
    movq    %rdx, %r14      # r14 = y

    # Broadcast 'a' to both double lanes
    movapd  %xmm0, %xmm3
    shufpd  $0, %xmm3, %xmm3     # xmm3 = [a, a]

    # If n is less than 1, we're done (but n >= 1 per spec)
    cmpq    $1, %r12
    jl      .L_done

    # r15 will be our loop counter (number of elements remaining)
    movq    %r12, %r15      # r15 = n

.L_loop_start:
    cmpq    $2, %r15
    jl      .L_scalar_done  # if less than 2 elements left, go to scalar handling

    # Load 2 doubles from x
    movapd  (%r13), %xmm1
    addq    $16, %r13

    # Load 2 doubles from y
    movapd  (%r14), %xmm2
    addq    $16, %r14

    # Compute a * x[i] + y[i]
    mulpd   %xmm3, %xmm1         # xmm1 = [a*x[0], a*x[1]]
    addpd   %xmm2, %xmm1         # xmm1 = [a*x[0]+y[0], a*x[1]+y[1]]

    # Store result back to y (we already advanced r14)
    movapd  %xmm1, -16(%r14)

    # Update remaining count
    subq    $2, %r15
    jmp     .L_loop_start

.L_scalar_done:
    # Handle remaining 0 or 1 element(s)
    cmpq    $1, %r15
    je      .L_scalar_one

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.L_scalar_one:
    # Process one remaining element
    movsd   (%r13), %xmm1
    addq    $8, %r13
    mulsd   %xmm0, %xmm1
    movsd   (%r14), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r14

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size axpy, .-axpy
