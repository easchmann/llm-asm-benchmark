    .text
    .globl histogram
    .type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out the hist array (nbins elements)
    vpxor %ymm0, %ymm0, %ymm0
    xorl %eax, %eax                 # offset = 0
    movq %rdx, %r8                  # remaining = nbins

.zero_loop:
    cmpq $4, %r8
    jl .zero_rem
    vmovdqu %ymm0, (%rcx,%rax)      # store 4 zero longs
    addq $32, %rax
    subq $4, %r8
    jmp .zero_loop

.zero_rem:
    cmpq $0, %r8
    je .zero_done
    movq $0, (%rcx,%rax)
    addq $8, %rax
    decq %r8
    jmp .zero_rem

.zero_done:

    # Count occurrences in data
    xorl %eax, %eax                 # offset = 0
    movq %rdi, %r8                  # remaining = n

.count_loop4:
    cmpq $4, %r8
    jl .count_rem

    # Load 4 data values into YMM1
    vmovdqu (%rsi,%rax), %ymm1
    # Extract the two 128-bit halves
    vextracti128 $0, %ymm1, %xmm2   # data[i..i+1]
    vextracti128 $1, %ymm1, %xmm3   # data[i+2..i+3]

    # Process element 0
    vpextrq $0, %xmm2, %r9
    movq (%rcx,%r9,8), %r10
    incq %r10
    movq %r10, (%rcx,%r9,8)

    # Process element 1
    vpextrq $1, %xmm2, %r9
    movq (%rcx,%r9,8), %r10
    incq %r10
    movq %r10, (%rcx,%r9,8)

    # Process element 2
    vpextrq $0, %xmm3, %r9
    movq (%rcx,%r9,8), %r10
    incq %r10
    movq %r10, (%rcx,%r9,8)

    # Process element 3
    vpextrq $1, %xmm3, %r9
    movq (%rcx,%r9,8), %r10
    incq %r10
    movq %r10, (%rcx,%r9,8)

    addq $32, %rax
    subq $4, %r8
    jmp .count_loop4

.count_rem:
    cmpq $0, %r8
    je .count_done

    # Process remaining elements individually
    movq (%rsi,%rax), %r9
    movq (%rcx,%r9,8), %r10
    incq %r10
    movq %r10, (%rcx,%r9,8)
    addq $8, %rax
    decq %r8
    jmp .count_rem

.count_done:
    ret
    .size histogram, .-histogram
