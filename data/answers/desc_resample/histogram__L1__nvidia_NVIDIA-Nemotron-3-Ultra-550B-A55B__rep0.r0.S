.section .text
.globl histogram
.type histogram, @function
histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Move arguments to callee-saved registers
    # RDI = n, RSI = data, RDX = nbins, RCX = hist
    movq %rcx, %rbx     # %rbx = hist (output array base)
    movq %rsi, %r12     # %r12 = data (input array base)
    movq %rdi, %r13     # %r13 = n (element count)
    movq %rdx, %r14     # %r14 = nbins (histogram size)

    # Zero-initialize histogram array using rep stosq (fast memset)
    movq %rbx, %rdi     # Destination
    movq %r14, %rcx     # Count (nbins)
    xorq %rax, %rax     # Value 0
    rep stosq           # Zero nbins * 8 bytes

    # Main histogram loop
    testq %r13, %r13
    jz .Lfinish         # n >= 1 per constraints, but safe check

.Loop:
    # Process 4 elements per iteration (unrolled)
    cmpq $4, %r13
    jl .Lremainder

    # Prefetch next cache line of input data (64 bytes ahead)
    prefetcht0 64(%r12)

    # Element 0
    movq (%r12), %rax
    addq $8, %r12
    incq (%rbx,%rax,8)

    # Element 1
    movq (%r12), %rax
    addq $8, %r12
    incq (%rbx,%rax,8)

    # Element 2
    movq (%r12), %rax
    addq $8, %r12
    incq (%rbx,%rax,8)

    # Element 3
    movq (%r12), %rax
    addq $8, %r12
    incq (%rbx,%rax,8)

    subq $4, %r13
    jnz .Loop

.Lremainder:
    # Handle remaining 1-3 elements
    testq %r13, %r13
    jz .Lfinish
    movq (%r12), %rax
    addq $8, %r12
    incq (%rbx,%rax,8)
    decq %r13
    jnz .Lremainder

.Lfinish:
    # Restore callee-saved registers and return
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
