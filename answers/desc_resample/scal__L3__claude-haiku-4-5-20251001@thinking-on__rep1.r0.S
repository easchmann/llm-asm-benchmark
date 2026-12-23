.globl scal
.type scal, @function
scal:
    # Arguments (System V x86-64):
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (array of doubles)
    
    # Exit early if n <= 0
    cmp $0, %rdi
    jle .Ldone
    
    # Duplicate 'a' in xmm0 to get [a, a]
    unpcklpd %xmm0, %xmm0
    
    # Create ymm0 with [a, a, a, a] by broadcasting from memory
    sub $8, %rsp
    movsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    add $8, %rsp
    
    # Process 4 elements at a time with AVX2
    mov %rdi, %rax
    shr $2, %rax          # rax = n / 4
    
    test %rax, %rax
    jz .Lremainder
    
.Lloop_avx2:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add $32, %rsi
    dec %rax
    jnz .Lloop_avx2
    
.Lremainder:
    # Handle remaining 1-3 elements
    mov %rdi, %rax
    and $3, %rax          # rax = n % 4
    
    jz .Ldone
    
    # Process 2 elements at a time with SSE2
    cmp $2, %rax
    jl .Lremainder_single
    
    movupd (%rsi), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%rsi)
    add $16, %rsi
    sub $2, %rax
    
    test %rax, %rax
    jz .Ldone
    
.Lremainder_single:
    # Process 1 remaining element
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    
.Ldone:
    ret
