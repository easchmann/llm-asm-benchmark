.text
.globl scal
scal:
    # System V: rdi = n, rsi = x, xmm0 = a
    
    # Broadcast a to both lanes of xmm1
    movsd %xmm0, %xmm1        # copy a to xmm1
    unpcklpd %xmm1, %xmm1     # xmm1 = [a, a]
    
    # Process 2 elements at a time
    cmpq $1, %rdi
    jle .Lmaybe_odd           # if n <= 1, skip to remainder handling
    
    movq %rdi, %rcx           # n
    leaq -1(%rdi), %rdx       # n-1
    xorl %eax, %eax           # i = 0
    
.Lloop2:
    # Check if i < n-1 (i.e., we can safely process a pair)
    cmpq %rdx, %rax
    jge .Lmaybe_odd           # if i >= n-1, no more pairs
    
    movupd (%rsi, %rax, 8), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%rsi, %rax, 8)
    addq $2, %rax
    jmp .Lloop2
    
.Lmaybe_odd:
    # Check if there's one remaining element (i.e., i < n)
    cmpq %rdi, %rax
    jge .Ldone                # if i >= n, done
    
    # Handle the last element
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rax, 8)
    
.Ldone:
    ret
