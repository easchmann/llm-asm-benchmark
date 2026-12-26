.globl jacobi1d
jacobi1d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double *)
    # rcx = B (double *)
    
    # Return if tsteps <= 0
    test %rdi, %rdi
    jle .Ldone
    
    # Precompute n - 2 for loop bounds
    lea -2(%rsi), %r8
    
    # Load the constant 3.0 once (used in both loops)
    movsd .Lconst_3(%rip), %xmm3
    
.Louter_loop:
    # ========== Loop 1: Compute B from A ==========
    # for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    
    mov $1, %r9
    
.Lloop_b:
    cmp %r9, %r8
    jl .Lafter_b
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx, %r9, 8), %xmm0
    movsd (%rdx, %r9, 8), %xmm1
    movsd 8(%rdx, %r9, 8), %xmm2
    
    # Compute sum: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm3, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .Lloop_b
    
.Lafter_b:
    # ========== Loop 2: Compute A from B ==========
    # for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    
    mov $1, %r9
    
.Lloop_a:
    cmp %r9, %r8
    jl .Lafter_a
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx, %r9, 8), %xmm0
    movsd (%rcx, %r9, 8), %xmm1
    movsd 8(%rcx, %r9, 8), %xmm2
    
    # Compute sum: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm3, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .Lloop_a
    
.Lafter_a:
    # Decrement time step counter
    dec %rdi
    
    # Repeat if tsteps > 0
    jnz .Louter_loop
    
.Ldone:
    ret

.section .rodata
.Lconst_3:
    .double 3.0
