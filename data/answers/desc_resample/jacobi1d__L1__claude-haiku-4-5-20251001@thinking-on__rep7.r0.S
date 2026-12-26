.text
.globl jacobi1d
jacobi1d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jz .Ldone
    
    # Check if n <= 2 (need at least 3 elements)
    cmp $3, %rsi
    jl .Ldone
    
    # Compute n-2 (number of interior elements to update)
    lea -2(%rsi), %r8
    
    # Load 1/3 into xmm15 (precompute for efficiency)
    movsd .Linv3(%rip), %xmm15
    
    # Initialize step counter
    xor %r9, %r9
    
.Lstep_loop:
    # Exit main loop when r9 >= tsteps
    cmp %rdi, %r9
    jge .Ldone
    
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    xor %r10, %r10
    
.Lloop_b:
    # Exit when r10 >= n-2
    cmp %r8, %r10
    jge .Lend_loop_b
    
    # Load A[r10], A[r10+1], A[r10+2]
    movsd (%rdx, %r10, 8), %xmm0
    movsd 8(%rdx, %r10, 8), %xmm1
    movsd 16(%rdx, %r10, 8), %xmm2
    
    # Sum the three values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Multiply by 1/3
    mulsd %xmm15, %xmm0
    
    # Store to B[r10+1] at offset (r10+1)*8
    movsd %xmm0, 8(%rcx, %r10, 8)
    
    inc %r10
    jmp .Lloop_b
    
.Lend_loop_b:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    xor %r10, %r10
    
.Lloop_a:
    # Exit when r10 >= n-2
    cmp %r8, %r10
    jge .Lend_loop_a
    
    # Load B[r10], B[r10+1], B[r10+2]
    movsd (%rcx, %r10, 8), %xmm0
    movsd 8(%rcx, %r10, 8), %xmm1
    movsd 16(%rcx, %r10, 8), %xmm2
    
    # Sum the three values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Multiply by 1/3
    mulsd %xmm15, %xmm0
    
    # Store to A[r10+1] at offset (r10+1)*8
    movsd %xmm0, 8(%rdx, %r10, 8)
    
    inc %r10
    jmp .Lloop_a
    
.Lend_loop_a:
    inc %r9
    jmp .Lstep_loop
    
.Ldone:
    ret

.section .rodata
.align 8
.Linv3:
    .double 0.333333333333333333
