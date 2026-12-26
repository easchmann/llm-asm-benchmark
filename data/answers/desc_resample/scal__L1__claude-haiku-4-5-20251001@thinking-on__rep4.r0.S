.globl scal
.type scal, @function
scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long) - number of elements
    # xmm0 = a (double) - scalar multiplier
    # rsi = x (double*) - pointer to array

    test %rdi, %rdi
    jle .done
    
    # Duplicate the scalar a to both 64-bit lanes: [a, a]
    movddup %xmm0, %xmm0
    
    xor %rax, %rax              # i = 0 (loop counter)
    mov %rdi, %rcx
    shr $1, %rcx                # rcx = n / 2 (number of pairs to process)
    
.loop2:
    # Process 2 doubles at a time
    test %rcx, %rcx
    jz .single_loop
    
    # Load 2 doubles: x[i] and x[i+1]
    movupd (%rsi, %rax, 8), %xmm1
    
    # Multiply both elements by a
    mulpd %xmm0, %xmm1
    
    # Store back
    movupd %xmm1, (%rsi, %rax, 8)
    
    add $2, %rax
    dec %rcx
    jmp .loop2
    
.single_loop:
    # Handle remaining single element (if n is odd)
    cmp %rdi, %rax
    jge .done
    
    # Load single double: x[i]
    movsd (%rsi, %rax, 8), %xmm1
    
    # Multiply by a
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi, %rax, 8)
    
    inc %rax
    jmp .single_loop
    
.done:
    ret

.size scal, .-scal
