.text
.globl scal
scal:
    # System V: rdi = n, rsi = x, xmm0 = a
    
    # Broadcast a to both lanes of xmm1
    movsd %xmm0, %xmm1        # copy a to xmm1
    unpcklpd %xmm1, %xmm1     # xmm1 = [a, a]
    
    # Process 2 elements at a time
    movq %rdi, %rcx           # n
    xorl %eax, %eax           # i = 0
    
    # Main loop - process pairs
    cmpq $1, %rcx
    jle .Lmaybe_odd           # if n <= 1, skip to remainder handling
    
.Lloop2:
    movupd (%rsi, %rax, 8), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%rsi, %rax, 8)
    addq $2, %rax
    cmpq %rax, %rcx
    jg .Lloop2
    
    # Check if we need to handle a final odd element
.Lmaybe_odd:
    testq $1, %rcx
    jz .Ldone                  # if n is even, done
    # n is odd, handle the last element
    decq %rcx                  # index of last element
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rcx, 8)
    
.Ldone:
    ret
