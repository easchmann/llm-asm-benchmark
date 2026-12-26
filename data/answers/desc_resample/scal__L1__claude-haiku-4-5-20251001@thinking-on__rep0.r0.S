.text
.globl scal
.type scal, @function
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jle .Ldone
    
    # Duplicate scalar to process 2 elements at a time
    movapd %xmm0, %xmm2
    shufpd $0, %xmm2, %xmm2       # xmm2 = [a, a]
    
    xor %rcx, %rcx
    
.Lloop:
    # Calculate remaining elements
    mov %rdi, %rax
    sub %rcx, %rax
    
    # Process 2 elements if possible
    cmp $2, %rax
    jl .Lscalar_tail
    
    # Load 2 doubles and multiply
    movupd (%rsi, %rcx, 8), %xmm1
    mulpd %xmm2, %xmm1
    movupd %xmm1, (%rsi, %rcx, 8)
    
    add $2, %rcx
    jmp .Lloop
    
.Lscalar_tail:
    # Handle remaining single elements
    cmp %rcx, %rdi
    jge .Ldone
    
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rcx, 8)
    
    inc %rcx
    jmp .Lscalar_tail
    
.Ldone:
    ret
