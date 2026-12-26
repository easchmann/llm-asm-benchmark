    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Move to callee-saved registers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %rbx      # rbx = y
    # tmp is in r9, we'll keep using r9 or move to another reg
    movq    %r9,  %r11      # r11 = tmp (r11 is caller-saved but we're inside the function)

    # Step 1: Zero out y[0..n-1]
    pxor    %xmm0, %xmm0
    testq   %r13, %r13
    je      zero_done
    movq    %r13, %rax
    negq    %rax
    # Use loop with negative counter
zero_loop:
    movapd  %xmm0, (%rbx, %rax, 8)
    addq    $1, %rax
    jne     zero_loop
zero_done:

    # Step 2: Outer loop over rows i = 0..m-1
    testq   %r12, %r12
    je      epilogue
    movq    $0, %rax            # rax = i = 0

row_loop:
    # rax = i
    # Compute row pointer: A + i * n * 8
    # We need: base = A, index = i * n, scale = 8
    # Use imul to compute i * n
    movq    %rax, %r10
    imulq   %r13, %r10          # r10 = i * n
    leaq    (%r14, %r10, 8), %r10   # r10 = &A[i][0]

    # Step 2a: Compute dot product: dot = sum(A[i][j] * x[j] for j in 0..n-1)
    pxor    %xmm1, %xmm1        # xmm1 = 0.0
    testq   %r13, %r13
    je      dot_done
    movq    %r13, %rcx          # rcx = j = 0

dot_loop:
    movsd   (%r10, %rcx, 8), %xmm2   # xmm2 = A[i][j]
    movsd   (%r15, %rcx, 8), %xmm3   # xmm3 = x[j]
    mulsd   %xmm3, %xmm2             # xmm2 = A[i][j] * x[j]
    addsd   %xmm2, %xmm1             # xmm1 += A[i][j] * x[j]
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      dot_loop
dot_done:

    # Store tmp[i] = xmm1
    movsd   %xmm1, (%r11, %rax, 8)

    # Step 2b: For each j, y[j] += A[i][j] * tmp[i]
    # xmm1 still holds tmp[i]
    testq   %r13, %r13
    je      update_done
    movq    $0, %rcx          # rcx = j = 0

update_loop:
    movsd   (%r10, %rcx, 8), %xmm2   # xmm2 = A[i][j]
    mulsd   %xmm1, %xmm2             # xmm2 = A[i][j] * tmp[i]
    movsd   (%rbx, %rcx, 8), %xmm3   # xmm3 = y[j]
    addsd   %xmm2, %xmm3             # xmm3 = y[j] + A[i][j] * tmp[i]
    movsd   %xmm3, (%rbx, %rcx, 8)   # y[j] = xmm3
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      update_loop
update_done:

    # Next row
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      row_loop

epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
