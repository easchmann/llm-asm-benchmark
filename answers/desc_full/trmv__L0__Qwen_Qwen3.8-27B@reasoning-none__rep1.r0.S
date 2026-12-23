    .text
    .globl trmv
    .type trmv, @function

trmv:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = L
    movq %rdx, %r13      # r13 = x

    cmpq $0, %rbx
    je .L_ret

    xorl %r14d, %r14d    # r14 = i (outer loop counter)

.L_outer:
    xorps %xmm0, %xmm0   # sum = 0.0
    xorl %r15d, %r15d    # r15 = j (inner loop counter)

.L_inner:
    # Load L[i*n + j] and x[j]
    # Compute offset for L: i*n + j
    # We need to compute r14 * rbx + r15
    # Let's compute this on the fly using a temp or use LEA/mul

    # Use %rax as temp for computing L index
    movq %r14, %rax
    mulq %rbx
    # %rax = i*n, %rdx = overflow (ignore for now, assuming n is reasonable)
    # Add j
    addq %r15, %rax
    # Load L[rax]
    movsd (%r12,%rax,1), %xmm1

    # Load x[j]
    movsd (%r13,%r15,8), %xmm2

    # sum += L[i*n+j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Increment j
    incq %r15
    cmpq %r14, %r15      # compare j with i
    jle .L_inner          # j <= i

    # Store y[i] = sum
    movsd %xmm0, (%rcx,%r14,8)

    # Increment i
    incq %r14
    cmpq %rbx, %r14
    jl .L_outer

.L_ret:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmv, .-trmv
