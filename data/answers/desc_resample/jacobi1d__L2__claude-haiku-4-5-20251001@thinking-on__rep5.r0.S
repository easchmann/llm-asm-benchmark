.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Arguments:
    # rdi = tsteps (number of time steps)
    # rsi = n (array size)
    # rdx = *A (pointer to array A)
    # rcx = *B (pointer to array B)
    
    # Edge case: check if tsteps <= 0
    test %rdi, %rdi
    jz .Ldone
    
    # Edge case: check if n < 3 (need at least 3 elements for interior points)
    cmp $3, %rsi
    jl .Ldone
    
    # r8 = n - 2 (last interior point index)
    mov %rsi, %r8
    sub $2, %r8
    
    # Preload constant 3.0 into xmm4 for all divisions
    movsd .Lthree(%rip), %xmm4
    
.Louter_loop:
    # Phase 1: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    mov $1, %rax
    
.Lphase1_loop:
    cmp %r8, %rax
    jg .Lphase1_done
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx,%rax,8), %xmm0
    movsd (%rdx,%rax,8), %xmm1
    movsd 8(%rdx,%rax,8), %xmm2
    
    # Sum the three values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm4, %xmm0
    
    # Store result in B[i]
    movsd %xmm0, (%rcx,%rax,8)
    
    inc %rax
    jmp .Lphase1_loop
    
.Lphase1_done:
    # Phase 2: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    mov $1, %rax
    
.Lphase2_loop:
    cmp %r8, %rax
    jg .Lphase2_done
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx,%rax,8), %xmm0
    movsd (%rcx,%rax,8), %xmm1
    movsd 8(%rcx,%rax,8), %xmm2
    
    # Sum the three values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm4, %xmm0
    
    # Store result in A[i]
    movsd %xmm0, (%rdx,%rax,8)
    
    inc %rax
    jmp .Lphase2_loop
    
.Lphase2_done:
    # Decrement time step counter and loop if not done
    dec %rdi
    jnz .Louter_loop
    
.Ldone:
    ret

.section .rodata
.balign 8
.Lthree:
    .double 3.0
