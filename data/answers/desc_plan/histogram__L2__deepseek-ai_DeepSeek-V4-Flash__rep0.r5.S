    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Move arguments to callee-saved
    movq %rcx, %rbx          # rbx = hist base
    movq %rdx, %r12          # r12 = nbins

    # Zero the histogram
    xorl %eax, %eax
zero_loop:
    cmpq %r12, %rax
    jge zero_done
    movq $0, (%rbx,%rax,8)
    incq %rax
    jmp zero_loop
zero_done:

    # Setup for counting
    movq %rdi, %rax
    leaq (%rsi,%rax,8), %r8  # r8 = data + n*8

count_loop:
    cmpq %r8, %rsi
    jae count_done

    # Check if at least 8 elements remain
    leaq 64(%rsi), %rax
    cmpq %r8, %rax
    ja scalar_tail

    # Vectorized path: load 8 longs
    vmovdqu (%rsi), %ymm0
    addq $64, %rsi

    # Extract lower 4 elements
    vextracti128 $0, %ymm0, %xmm1
    vpextrq $0, %xmm1, %r9
    incq (%rbx,%r9,8)
    vpextrq $1, %xmm1, %r9
    incq (%rbx,%r9,8)
    vpextrq $2, %xmm1, %r9
    incq (%rbx,%r9,8)
    vpextrq $3, %xmm1, %r9
    incq (%rbx,%r9,8)

    # Extract upper 4 elements
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %r9
    incq (%rbx,%r9,8)
    vpextrq $1, %xmm1, %r9
    incq (%rbx,%r9,8)
    vpextrq $2, %xmm1, %r9
    incq (%rbx,%r9,8)
    vpextrq $3, %xmm1, %r9
    incq (%rbx,%r9,8)

    jmp count_loop

scalar_tail:
    # Handle remaining 0-7 elements
tail_loop:
    cmpq %r8, %rsi
    jae count_done
    movq (%rsi), %r9
    incq (%rbx,%r9,8)
    addq $8, %rsi
    jmp tail_loop

count_done:
    popq %r12
    popq %rbx
    ret
