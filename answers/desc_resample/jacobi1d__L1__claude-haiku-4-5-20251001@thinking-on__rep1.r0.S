.globl jacobi1d

.text

jacobi1d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Compute n - 2 (upper loop bound)
    mov %rsi, %r10
    sub $2, %r10
    
    # Initialize step counter
    xor %r8, %r8
    
.Lstep_loop:
    # Check if we've completed all time steps
    cmp %r8, %rdi
    jge .Lend
    
    # === First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ===
    
    mov $1, %r9             # i = 1
    
.Lfirst_loop:
    # Check loop condition: if i > n-2, exit loop
    cmp %r9, %r10
    jl .Lfirst_loop_end
    
    # Compute index i-1
    mov %r9, %r11
    dec %r11
    
    # Sum: A[i-1] + A[i] + A[i+1]
    movsd (%rdx, %r11, 8), %xmm0  # Load A[i-1]
    movsd (%rdx, %r9, 8), %xmm1   # Load A[i]
    addsd %xmm1, %xmm0            # Add to running sum
    
    # i+1
    mov %r9, %r11
    inc %r11
    movsd (%rdx, %r11, 8), %xmm1  # Load A[i+1]
    addsd %xmm1, %xmm0            # Add to running sum
    
    # Multiply by 1/3
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store result in B[i]
    movsd %xmm0, (%rcx, %r9, 8)
    
    # Next iteration
    inc %r9
    jmp .Lfirst_loop
    
.Lfirst_loop_end:
    
    # === Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ===
    
    mov $1, %r9             # i = 1
    
.Lsecond_loop:
    # Check loop condition: if i > n-2, exit loop
    cmp %r9, %r10
    jl .Lsecond_loop_end
    
    # Compute index i-1
    mov %r9, %r11
    dec %r11
    
    # Sum: B[i-1] + B[i] + B[i+1]
    movsd (%rcx, %r11, 8), %xmm0  # Load B[i-1]
    movsd (%rcx, %r9, 8), %xmm1   # Load B[i]
    addsd %xmm1, %xmm0            # Add to running sum
    
    # i+1
    mov %r9, %r11
    inc %r11
    movsd (%rcx, %r11, 8), %xmm1  # Load B[i+1]
    addsd %xmm1, %xmm0            # Add to running sum
    
    # Multiply by 1/3
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store result in A[i]
    movsd %xmm0, (%rdx, %r9, 8)
    
    # Next iteration
    inc %r9
    jmp .Lsecond_loop
    
.Lsecond_loop_end:
    
    # Next time step
    inc %r8
    jmp .Lstep_loop
    
.Lend:
    ret

.section .rodata
.align 8
.LC0:
    .double 0.3333333333333333
