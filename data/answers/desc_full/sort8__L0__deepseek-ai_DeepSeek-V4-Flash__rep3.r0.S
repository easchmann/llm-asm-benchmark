    .globl sort8
    .text
sort8:
    # rdi = n, rsi = a
    xorl %eax, %eax              # g = 0

.Louter:
    cmpq %rdi, %rax
    jge .Ldone

    # Load v = a + g (8 longs) into ymm0
    movq %rsi, %rcx
    addq %rax, %rcx              # rcx = a + g
    vmovdqu (%rcx), %ymm0

    # NET pairs: 19 pairs
    leaq .LNET(%rip), %rdx
    xorl %r8d, %r8d              # c = 0

.Linner:
    movslq (%rdx,%r8,4), %r9     # NET[c][0]
    movslq 4(%rdx,%r8,4), %r10   # NET[c][1]

    # Extract elements from ymm0: indices 0..7
    # Use vpextrq or manual pextrq: we'll use vpextrq (AVX) for each index
    vpextrq $0, %ymm0, %r11      # lo = v[i0]
    vpextrq $1, %ymm0, %r12      # hi = v[i1]

    # Compare
    cmpq %r12, %r11
    jle .Lnext                    # if lo <= hi, skip

    # Swap: place hi in [i0], lo in [i1]
    vpinsrq $0, %r12, %ymm0, %ymm0   # replace element 0
    vpinsrq $1, %r11, %ymm0, %ymm0   # replace element 1
    jmp .Ldone_inner

.Lnext:
    incl %r8d
    cmpl $19, %r8d
    jl .Linner
    jmp .Lstore

.Ldone_inner:
    # For this pair we've swapped, must continue with next pair
    incl %r8d
    cmpl $19, %r8d
    jl .Linner

.Lstore:
    vmovdqu %ymm0, (%rcx)        # write back
    addq $8, %rax                # g += 8
    jmp .Louter

.Ldone:
    ret

.section .rodata
.LNET:
    .long 0,1
    .long 2,3
    .long 4,5
    .long 6,7
    .long 0,2
    .long 1,3
    .long 4,6
    .long 5,7
    .long 1,2
    .long 5,6
    .long 0,4
    .long 3,7
    .long 1,5
    .long 2,6
    .long 1,4
    .long 3,6
    .long 2,4
    .long 3,5
    .long 3,4
