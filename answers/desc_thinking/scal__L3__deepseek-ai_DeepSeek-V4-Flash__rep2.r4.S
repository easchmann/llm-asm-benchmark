.text
.globl scal
scal:
    # System V: rdi = n, rsi = x, xmm0 = a
    
    # Broadcast a to both lanes of xmm1
    movsd %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1      # xmm1 = [a, a]
    
    # Handle the case n == 1 separately (avoid scanning logic errors)
    cmpq $1, %rdi
    jne .Lnot_one
    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi)
    ret

.Lnot_one:
    # Process 2 elements at a time, loop while i+1 < n
    xorl %eax, %eax            # i = 0
    leaq -2(%rdi), %rdx        # n-2
.Lloop2:
    cmpq %rdx, %rax
    jg .Lmaybe_odd             # if i > n-2 → only one or zero left
    
    movupd (%rsi, %rax, 8), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%rsi, %rax, 8)
    addq $2, %rax
    jmp .Lloop2

.Lmaybe_odd:
    # Check if one element remains (i < n)
    cmpq %rdi, %rax
    jge .Ldone
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rax, 8)
    
.Ldone:
    ret
