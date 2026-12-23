    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12

    # Move arguments to callee-saved registers
    movq %rcx, %rbx          # rbx = hist base
    movq %rdx, %r12          # r12 = nbins

    # Zero the histogram
    xorl %eax, %eax          # i = 0
zero_loop:
    cmpq %r12, %rax
    jge zero_done
    movq $0, (%rbx,%rax,8)   # hist[i] = 0
    incq %rax
    jmp zero_loop
zero_done:

    # Setup for counting
    movq %rdi, %rax          # rdi = n 
    leaq (%rsi,%rax,8), %r8  # r8 = data + n*8 (end pointer)

    # Main counting loop
count_loop:
    cmpq %r8, %rsi
    jae count_done           # if data >= end, done

    # Check if we have at least 8 elements remaining
    leaq 64(%rsi), %rax
    cmpq %r8, %rax
    ja scalar_tail           # if less than 64 bytes remain, go scalar

    # Vectorized path: load 8 longs
    vmovdqu (%rsi), %ymm0
    addq $64, %rsi           # advance data pointer

    # Extract each element from ymm0
    # Elements 0-3 are in the lower 128-bit lane (xmm0)
    vpextrq $0, %xmm0, %r9
    incq (%rbx,%r9,8)
    vpextrq $1, %xmm0, %r9
    incq (%rbx,%r9,8)
    vpextrq $2, %xmm0, %r9
    incq (%rbx,%r9,8)
    vpextrq $3, %xmm0, %r9
    incq (%rbx,%r9,8)

    # Extract the upper 128-bit lane into xmm1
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
    # Restore callee-saved registers and return
    popq %r12
    popq %rbx
    ret
