    .text
    .globl atax
    .type atax, @function

atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Set up pointers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %rbx      # rbx = y
    movq    %r9,  %r10      # r10 = tmp

    # Zero out y[0..n-1]
    # We need to set y[j] = 0 for j = 0..n-1
    testq   %r13, %r13
    je      .Ldone

    # Zero y using a loop
    movq    %r13, %rcx
    xorps   %xmm0, %xmm0
    xorps   %xmm1, %xmm1
    # Store zeros in y
    .Lzero_y:
    cmpq    $0, %rcx
    jle     .Lzero_y_done
    movsd   %xmm0, 0(%rbx, %rcx, 8)
    subq    $1, %rcx
    # Check if we should vectorize: if n >= 2, use movupd
    # Actually, let's just do scalar for simplicity, or use a small loop
    # Let me redo this more efficiently

    # Actually let me restart the zeroing of y more carefully
    # Let me use a simple loop

    # Hmm, let me restructure. I'll zero y in a simple loop first.

.Lzero_y_loop:
    testq   %r13, %r13
    jle     .Lzero_y_done2
    # Use y register? No, let me use a counter
    # I already saved rbx = y pointer
    # Let me just do a scalar loop for zeroing y
    # Actually, for efficiency, let me use a counter

    # Let me just use a simple approach: loop over n and store 0.0
    # But I've already started with rcx. Let me redo.

    # Reset: zero y[0..n-1]
    movq    %r13, %rcx
    xorps   %xmm0, %xmm0
    .Lzero_y_scalar:
    testq   %rcx, %rcx
    jle     .Lzero_y_done3
    movsd   %xmm0, (%rbx, %rcx, 8)
    subq    $1, %rcx
    jmp     .Lzero_y_scalar
    .Lzero_y_done3:
    .Lzero_y_done2:
    .Lzero_y_done:

    # Now the main loops
    # For i = 0..m-1:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    #   for j = 0..n-1: y[j] += A[i*n+j] * tmp[i]

    # Outer loop over i
    xorq    %r11, %r11      # r11 = i
    .Louter:
    cmpq    %r12, %r11
    jge     .Ldone

    # Compute tmp[i] = dot product of A[i*n .. i*n+n-1] and x[0..n-1]
    movq    %r11, %rax
    imulq   %r13, %rax       # rax = i*n
    leaq    (%r14, %rax, 8), %r9  # r9 = &A[i*n]

    # Compute dot product: sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # Scalar loop for simplicity and correctness
    movq    %r13, %rcx       # rcx = j
    xorps   %xmm0, %xmm0     # accumulator = 0
    .Linner1:
    testq   %rcx, %rcx
    jle     .Linner1_done
    subq    $1, %rcx
    # j = rcx
    movsd   (%r9, %rcx, 8), %xmm1    # xmm1 = A[i*n + j]
    movsd   (%r15, %rcx, 8), %xmm2   # xmm2 = x[j]
    mulsd   %xmm2, %xmm1             # xmm1 = A[i*n+j] * x[j]
    addsd   %xmm1, %xmm0             # xmm0 += xmm1
    jmp     .Linner1
    .Linner1_done:
    # xmm0 = tmp[i]
    movq    %r11, %rax
    movsd   %xmm0, (%r10, %rax, 8)   # tmp[i] = xmm0

    # Now second inner loop: for j = 0..n-1: y[j] += A[i*n+j] * tmp[i]
    # xmm0 still holds tmp[i]
    movq    %r13, %rcx       # rcx = j
    .Linner2:
    testq   %rcx, %rcx
    jle     .Linner2_done
    subq    $1, %rcx
    # j = rcx
    movsd   (%r9, %rcx, 8), %xmm1    # xmm1 = A[i*n + j]
    mulsd   %xmm0, %xmm1             # xmm1 = A[i*n+j] * tmp[i]
    movsd   (%rbx, %rcx, 8), %xmm2   # xmm2 = y[j]
    addsd   %xmm1, %xmm2             # xmm2 += xmm1
    movsd   %xmm2, (%rbx, %rcx, 8)   # y[j] = xmm2
    jmp     .Linner2
    .Linner2_done:

    # Increment i
    addq    $1, %r11
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
