.globl jacobi1d

jacobi1d:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double *)
    # rcx = B (double *)
    
    # Check if tsteps <= 0 or n <= 2
    test %rdi, %rdi
    jle .Lend
    cmp $2, %rsi
    jle .Lend
    
    # r9 = n - 1 (upper bound for interior loop)
    lea -1(%rsi), %r9
    
    # Preload 3.0 for divisions
    movsd .Lthree(%rip), %xmm3
    
    # Outer loop: repeat tsteps times
    .Louter:
    
    # Phase 1: Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %r8  # i = 1
    
    .Lloop1:
    cmp %r9, %r8
    jge .Lloop1_end
    
    # Load three values from A
    movsd -8(%rdx, %r8, 8), %xmm1  # A[i-1]
    movsd 0(%rdx, %r8, 8), %xmm0   # A[i]
    movsd 8(%rdx, %r8, 8), %xmm2   # A[i+1]
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    
    # Store result in B[i]
    movsd %xmm0, 0(%rcx, %r8, 8)
    
    inc %r8
    jmp .Lloop1
    
    .Lloop1_end:
    
    # Phase 2: Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %r8  # i = 1
    
    .Lloop2:
    cmp %r9, %r8
    jge .Lloop2_end
    
    # Load three values from B
    movsd -8(%rcx, %r8, 8), %xmm1  # B[i-1]
    movsd 0(%rcx, %r8, 8), %xmm0   # B[i]
    movsd 8(%rcx, %r8, 8), %xmm2   # B[i+1]
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    
    # Store result in A[i]
    movsd %xmm0, 0(%rdx, %r8, 8)
    
    inc %r8
    jmp .Lloop2
    
    .Lloop2_end:
    
    # Decrement tsteps counter and loop if needed
    dec %rdi
    jnz .Louter
    
    .Lend:
    ret

.section .rodata
.align 8
.Lthree:
    .double 3.0
