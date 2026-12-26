    .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %rbx
    pushq %rcx

    movq %rdi, %rcx          # n
    movq %rsi, %r12          # a
    movq %rdx, %rbx          # counts

    movq $0, %r8             # index i
    jmp .Lloop

.Lloop:
    # Load a[i]
    movq (%r12,%r8,8), %rax

    # popcount %rax into %rax
    # Use BMI2 if available? The problem says we may use SSE2, AVX, AVX2.
    # Let's use a portable approach with bit tricks or use POPCNT if available.
    # Since the environment is x86-64 Linux and we can use various instructions,
    # let's use the popcnt instruction if we assume it's available, or use a
    # sequence of bit operations.
    # Actually, let's just use the popcnt instruction. Most modern x86-64
    # processors support it. If not, we'd need a fallback, but the problem
    # doesn't specify. Let me use a portable bit-manipulation approach to be safe.
    # 
    # Portable popcount for 64-bit:
    # rax = rax - (rax >> 1) & 0x5555555555555555
    # rax = (rax & 0x3333333333333333) + ((rax >> 2) & 0x3333333333333333)
    # rax = (rax + (rax >> 4)) & 0x0f0f0f0f0f0f0f0f
    # rax = rax * 0x0101010101010101
    # rax >>= 56
    #
    # Alternatively, we can use the POPCNT instruction which is part of BMI1.
    # Let me check: the problem says "You may use SSE2, AVX and AVX2 instructions."
    # POPCNT is not in those sets explicitly. Let me use the bit-manipulation
    # sequence to be safe.
    
    movq %rax, %r9
    movq $0x5555555555555555, %r10
    shrq $1, %r9
    andq %r10, %r9
    subq %r9, %rax
    # rax = original - (original >> 1) & 0x555...

    movq $0x3333333333333333, %r10
    movq %rax, %r9
    shrq $2, %r9
    andq %r10, %r9
    andq %r10, %rax
    addq %r9, %rax
    # rax = (rax & 0x333...) + ((rax >> 2) & 0x333...)

    movq $0x0f0f0f0f0f0f0f0f, %r10
    shrq $4, %r9
    movq %rax, %r9
    addq %r9, %rax
    andq %r10, %rax
    # rax = (rax + (rax >> 4)) & 0x0f0f...

    movq $0x0101010101010101, %r10
    mulq %r10
    shrq $56, %rax
    # Now %rax has the popcount

    movq %rax, (%rbx,%r8,8)  # counts[i] = popcount

    incq %r8
    cmpq %rcx, %r8
    jl .Lloop

    popq %rcx
    popq %rbx
    popq %r12
    movq %rbp, %rsp
    popq %rbp
    ret

    .size popcount, .-popcount
