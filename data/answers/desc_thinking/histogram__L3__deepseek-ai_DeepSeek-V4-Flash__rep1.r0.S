.text
.globl histogram
histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    movq %rdi, %r13        # r13 = n
    movq %rsi, %r14        # r14 = data
    movq %rdx, %r15        # r15 = nbins
    movq %rcx, %r12        # r12 = hist

    # Zero out hist array
    xorl %eax, %eax
    movq %r15, %rcx
.Lzero_hist:
    testq %rcx, %rcx
    jz .Lzero_done
    movq %rax, (%r12,%rcx,8)
    decq %rcx
    jmp .Lzero_hist
.Lzero_done:

    # Process data in blocks of 8 with AVX2
    xorl %eax, %eax
    movq %r13, %rcx
    movq %r14, %rsi

    # Main loop - process 8 elements at a time (256-bit)
.Lprocess_loop:
    cmpq $8, %rcx
    jl .Lsmall_loop

    # Process 8 elements
    vmovdqu (%rsi), %ymm0
    vpxor %ymm1, %ymm1, %ymm1

    # For each of 8 elements, increment hist[value]
    # Unroll to avoid dependency chains
    vpextrq $0, %xmm0, %r8
    incl (%r12,%r8,8)
    vpextrq $1, %xmm0, %r8
    incl (%r12,%r8,8)
    vpextrq $2, %xmm0, %r8
    incl (%r12,%r8,8)
    vpextrq $3, %xmm0, %r8
    incl (%r12,%r8,8)

    vpextrq $0, %xmm1, %r8   # upper 128 bits
    vpextrq $1, %xmm1, %r8
    incl (%r12,%r8,8)
    vpextrq $2, %xmm1, %r8
    incl (%r12,%r8,8)
    vpextrq $3, %xmm1, %r8
    incl (%r12,%r8,8)

    addq $64, %rsi           # move past 8 longs
    subq $8, %rcx
    jmp .Lprocess_loop

.Lsmall_loop:
    testq %rcx, %rcx
    jz .Ldone
    movq (%rsi), %r8
    incl (%r12,%r8,8)
    addq $8, %rsi
    decq %rcx
    jmp .Lsmall_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
