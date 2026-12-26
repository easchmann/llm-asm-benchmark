    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V x86-64:
    #   rdi = n
    #   rsi = L (const double *)
    #   rdx = x (const double *)
    #   rcx = y (double *)

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    movq    %rsp, %rbp

    # Local variables on the stack:
    # We'll keep i (row index) in %r12
    # j (column index within row) in %r13
    # L in %r14
    # x in %r15
    # y in %r8
    # n in %r9

    movq    %rdi, %r9       # n
    movq    %rsi, %r14      # L
    movq    %rdx, %r15      # x
    movq    %rcx, %r8       # y

    # If n == 0, nothing to do (though n >= 1 per spec)
    testq   %r9, %r9
    jle     .Ldone

.Louter:
    # i = 0, 1, ..., n-1
    # We'll use %r12 as the row counter i
    movq    $0, %r12

.Lrow:
    # For row i, compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    # Load x[0], x[1], ..., x[i] and multiply by L[i*n + 0], L[i*n + 1], ..., L[i*n + i]

    # We'll do this with a simple loop for clarity, using SSE for accumulation
    # Actually, let's use scalar loads and multiplies for simplicity and correctness

    # j goes from 0 to i
    # Accumulator in xmm0 (double precision)
    xorpd   %xmm0, %xmm0

    movq    %r12, %r13      # j = 0 initially, but we'll set up differently

    # Base pointer to L[i*n + 0]
    movq    %r12, %rax
    imulq   %r9, %rax       # rax = i * n
    leaq    (%r14, %rax, 8), %rax   # rax = &L[i*n + 0]
    # rax now points to L[i][0]

    # We need to sum L[i*n + j] * x[j] for j = 0 to i
    # Let's use a loop
    xorq    %rbx, %rbx      # j = 0

.Linner:
    # Load L[i*n + j]
    movsd   (%rax, %rbx, 8), %xmm1
    # Load x[j]
    movsd   (%r15, %rbx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rbx
    cmpq    %r12, %rbx
    jle     .Linner

    # Store result to y[i]
    movsd   %xmm0, (%r8, %r12, 8)

    # Next row
    incq    %r12
    cmpq    %r9, %r12
    jl      .Lrow

.Ldone:
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
