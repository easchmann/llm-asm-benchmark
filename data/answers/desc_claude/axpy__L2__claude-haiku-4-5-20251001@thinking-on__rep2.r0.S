.globl axpy
.type axpy, @function
axpy:
    # Arguments (System V x86-64 ABI):
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)
    
    test %rdi, %rdi
    jle .done
    
    xor %rcx, %rcx          # rcx = current element index
    
    # Calculate number of 2-element chunks
    mov %rdi, %rax
    shr $1, %rax            # rax = n / 2
    test %rax, %rax
    jz .scalar_loop
    
    # Broadcast 'a' to both elements: xmm0 = [a, a]
    unpcklpd %xmm0, %xmm0
    
.vector_loop:
    # Load 2 doubles from x[rcx..rcx+1]
    movupd (%rsi, %rcx, 8), %xmm1
    
    # Multiply by a
    mulpd %xmm0, %xmm1
    
    # Load 2 doubles from y[rcx..rcx+1]
    movupd (%rdx, %rcx, 8), %xmm2
    
    # Add: xmm1 = xmm1 + xmm2
    addpd %xmm2, %xmm1
    
    # Store result back to y[rcx..rcx+1]
    movupd %xmm1, (%rdx, %rcx, 8)
    
    # Next 2 elements
    add $2, %rcx
    dec %rax
    jnz .vector_loop
    
.scalar_loop:
    # Process remaining element (at most 1)
    cmp %rcx, %rdi
    jle .done
    
    # y[rcx] += a * x[rcx]
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp .scalar_loop
    
.done:
    ret
