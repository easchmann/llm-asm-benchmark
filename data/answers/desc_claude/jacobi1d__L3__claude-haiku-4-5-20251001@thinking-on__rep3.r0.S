.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps > 0 and n >= 3
    cmp $0, %rdi
    jle .done
    cmp $3, %rsi
    jl .done
    
    # Precompute n-1 in r9
    mov %rsi, %r9
    dec %r9
    
    # Load constant 1/3 into xmm0
    lea .div3(%rip), %rax
    movsd (%rax), %xmm0
    
.time_loop:
    # Update B: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
    mov $1, %r8
    
.b_loop:
    cmp %r9, %r8
    jge .b_done
    
    # Compute sum of A[i-1], A[i], A[i+1]
    movsd -8(%rdx,%r8,8), %xmm1
    addsd (%rdx,%r8,8), %xmm1
    addsd 8(%rdx,%r8,8), %xmm1
    
    # Divide by 3 and store to B[i]
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%r8,8)
    
    inc %r8
    jmp .b_loop
    
.b_done:
    # Update A: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
    mov $1, %r8
    
.a_loop:
    cmp %r9, %r8
    jge .a_done
    
    # Compute sum of B[i-1], B[i], B[i+1]
    movsd -8(%rcx,%r8,8), %xmm1
    addsd (%rcx,%r8,8), %xmm1
    addsd 8(%rcx,%r8,8), %xmm1
    
    # Divide by 3 and store to A[i]
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%r8,8)
    
    inc %r8
    jmp .a_loop
    
.a_done:
    # Decrement time counter and loop if not zero
    dec %rdi
    jnz .time_loop
    
.done:
    ret

.section .data
.align 8
.div3: .double 0.3333333333333333
