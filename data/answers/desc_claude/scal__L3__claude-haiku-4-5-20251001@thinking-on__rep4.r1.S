.section .text
.globl scal

scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements, long)
    # xmm0 = a (scalar multiplier, double)
    # rsi = x (pointer to array of doubles)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .Ldone
    
    # Duplicate scalar across both 64-bit lanes of xmm0
    # This allows us to use mulpd for 2 elements at a time
    unpcklpd %xmm0, %xmm0    # xmm0 = [a, a]
    
    # Initialize element counter
    xor %rax, %rax           # rax = 0 (element counter)
    mov %rdi, %rcx
    shr $1, %rcx             # rcx = n / 2 (number of pairs)
    
.Lloop_pairs:
    test %rcx, %rcx
    jz .Lremainder
    
    # Load 2 doubles from x
    movupd (%rsi, %rax, 8), %xmm1
    
    # Multiply by scalar (duplicated in both lanes of xmm0)
    mulpd %xmm0, %xmm1
    
    # Store result back
    movupd %xmm1, (%rsi, %rax, 8)
    
    # Move to next pair of elements
    add $2, %rax
    dec %rcx
    jmp .Lloop_pairs
    
.Lremainder:
    # Handle odd element if n is odd
    test $1, %rdi
    jz .Ldone
    
    # Load single double
    movsd (%rsi, %rax, 8), %xmm1
    
    # Multiply by scalar (lower lane of xmm0)
    mulsd %xmm0, %xmm1
    
    # Store result
    movsd %xmm1, (%rsi, %rax, 8)
    
.Ldone:
    ret
