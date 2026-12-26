.text
.globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    
    # Broadcast a to both lanes
    movsd %xmm0, %xmm1        # copy a to xmm1
    unpcklpd %xmm1, %xmm1     # xmm1 = [a, a]
    
    # Process 2 elements at a time
    movq %rdi, %rcx           # n
    xorl %eax, %eax           # i = 0
.Lloop2:
    cmpq %rcx, %rax
    jge .Ldone2
    movupd (%rsi, %rax, 8), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%rsi, %rax, 8)
    addq $2, %rax
    jmp .Lloop2
.Ldone2:
    
    # Handle odd n if needed
    testq $1, %rcx
    jz .Lfinal
    decq %rcx                 # last index
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rcx, 8)
.Lfinal:
    
    ret
