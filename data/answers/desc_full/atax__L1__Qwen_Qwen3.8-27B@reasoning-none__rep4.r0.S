    .file   "atax.s"
    .globl  atax
    .type   atax, @function

    .text
    .p2align 4

atax:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A (m x n, row-major)
    # %rcx = x (n doubles)
    # %r8  = y (n doubles)
    # %r9  = tmp (m doubles)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %rbx      # rbx = y
    movq    %r9,  %rbp      # rbp = tmp

    # -------------------------------------------------------------------------
    # Step 1: Zero y[0..n-1]
    # -------------------------------------------------------------------------
    xorps   %xmm0, %xmm0
    movapd  %xmm0, %xmm1
    leaq    (%rbx), %rax
    movq    %r13, %rcx
    # Loop n times, storing 8 bytes of zero each iteration
    # For efficiency, we could store 16 bytes at a time, but keep it simple.
.Lzero_loop:
    testq   %rcx, %rcx
    je      .Lzero_done
    decq    %rcx
    movsd   %xmm0, 0(%rax)
    addq    $8, %rax
    jmp     .Lzero_loop
.Lzero_done:

    # -------------------------------------------------------------------------
    # Step 2: For i = 0 to m-1:
    #   Compute tmp[i] = dot product of row i of A with x
    #   Then for j = 0 to n-1: y[j] += A[i*n+j] * tmp[i]
    # -------------------------------------------------------------------------
    xorl    %eax, %eax      # i = 0

.Louter_loop:
    cmpq    %r12, %rax
    jge     .Lfinished

    # rax = i
    # Compute ptr to row i: A + i * n
    movq    %r13, %rcx
    imulq   %rcx, %rax, %rcx   # rcx = i * n
    leaq    (%r14, %rcx), %rdx # rdx = &A[i*n]

    # --- Compute dot product: sum_{j=0}^{n-1} A[i*n+j] * x[j] ---
    # Accumulate in %xmm0
    xorps   %xmm0, %xmm0
    leaq    (%r15), %rsi       # rsi = &x[0]
    movq    %r13, %rdi         # rdi = n
    leaq    (%rdx), %rcx       # rcx = &A[i*n] (row pointer, same as rdx)

.Ldot_loop:
    testq   %rdi, %rdi
    je      .Ldot_done
    decq    %rdi
    movsd   0(%rcx), %xmm1
    mulsd   0(%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rcx
    addq    $8, %rsi
    jmp     .Ldot_loop
.Ldot_done:

    # Store tmp[i] = xmm0
    movq    %r12, %rdi
    # tmp + i*8
    leaq    (%rbp, %rax, 8), %rdx
    movsd   %xmm0, 0(%rdx)

    # --- Update y: for j=0..n-1, y[j] += A[i*n+j] * tmp[i] ---
    # tmp[i] is in %xmm0 (still there)
    # We need A[i*n+j] for each j, and update y[j].
    leaq    (%rbx), %rsi       # rsi = &y[0]
    leaq    (%r14, %rcx), %rdx # rdx = &A[i*n] -- wait, rcx was modified in dot loop
    # Recompute: rdx should be &A[i*n]
    movq    %r13, %rcx
    imulq   %r13, %rax, %rcx
    leaq    (%r14, %rcx), %rdx  # rdx = &A[i*n]

    movq    %r13, %rdi         # rdi = n

.Lupdate_loop:
    testq   %rdi, %rdi
    je      .Lupdate_done
    decq    %rdi
    movsd   0(%rdx), %xmm1
    mulsd   %xmm0, %xmm1       # xmm1 = A[i*n+j] * tmp[i]
    addsd   %xmm1, 0(%rsi)     # y[j] += xmm1
    addq    $8, %rdx
    addq    $8, %rsi
    jmp     .Lupdate_loop
.Lupdate_done:

    # Increment i
    incq    %rax
    jmp     .Louter_loop

.Lfinished:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   atax, .-atax
