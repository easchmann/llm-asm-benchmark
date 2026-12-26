.section .data
three: .double 3.0

.section .text
.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Load the constant 3.0 into xmm15
    movsd three(%rip), %xmm15
    
    # Outer loop: for t = 0; t < tsteps; t++
    xor %r8, %r8            # t = 0
    
.L_tsteps_loop:
    cmp %r8, %rdi           # Compare t with tsteps
    jle .L_done             # Exit if t >= tsteps
    
    # Precompute n - 1 for the inner loop bounds
    mov %rsi, %r10
    dec %r10                # r10 = n - 1
    
    # ========== First inner loop: Compute B[i] from A ==========
    mov $1, %r9             # i = 1
    
.L_compute_B:
    cmp %r10, %r9           # Compare i with n - 1
    jge .L_inner_done_B     # Exit if i >= n - 1
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movsd -8(%rdx,%r9,8), %xmm0  # Load A[i-1]
    addsd (%rdx,%r9,8), %xmm0     # Add A[i]
    addsd 8(%rdx,%r9,8), %xmm0    # Add A[i+1]
    divsd %xmm15, %xmm0            # Divide by 3.0
    movsd %xmm0, (%rcx,%r9,8)     # Store to B[i]
    
    inc %r9
    jmp .L_compute_B
    
.L_inner_done_B:
    # ========== Second inner loop: Compute A[i] from B ==========
    mov $1, %r9             # i = 1
    
.L_compute_A:
    cmp %r10, %r9           # Compare i with n - 1
    jge .L_inner_done_A     # Exit if i >= n - 1
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movsd -8(%rcx,%r9,8), %xmm0  # Load B[i-1]
    addsd (%rcx,%r9,8), %xmm0     # Add B[i]
    addsd 8(%rcx,%r9,8), %xmm0    # Add B[i+1]
    divsd %xmm15, %xmm0            # Divide by 3.0
    movsd %xmm0, (%rdx,%r9,8)     # Store to A[i]
    
    inc %r9
    jmp .L_compute_A
    
.L_inner_done_A:
    inc %r8
    jmp .L_tsteps_loop
    
.L_done:
    ret
