.globl jacobi1d

jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A pointer
    # rcx = B pointer
    
    # Load constant 3.0
    movsd .const_3_0(%rip), %xmm3
    
    # Compute n - 1 and store in r10
    mov %rsi, %r10
    dec %r10
    
    # Initialize time step counter
    xor %r8, %r8
    
    # Outer loop: for each time step
.time_loop:
    cmp %rdi, %r8
    jge .done
    
    # First inner loop: compute B from A
    # for i = 1 to n - 2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r9
    
.loop_b:
    cmp %r10, %r9
    jge .loop_a_start
    
    # Load and sum A[i-1] + A[i] + A[i+1]
    movsd -8(%rdx, %r9, 8), %xmm0  # A[i-1]
    addsd (%rdx, %r9, 8), %xmm0    # A[i]
    addsd 8(%rdx, %r9, 8), %xmm0   # A[i+1]
    
    # Divide by 3.0 and store to B[i]
    divsd %xmm3, %xmm0
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .loop_b
    
    # Second inner loop: compute A from B
    # for i = 1 to n - 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
.loop_a_start:
    mov $1, %r9
    
.loop_a:
    cmp %r10, %r9
    jge .time_loop_next
    
    # Load and sum B[i-1] + B[i] + B[i+1]
    movsd -8(%rcx, %r9, 8), %xmm0  # B[i-1]
    addsd (%rcx, %r9, 8), %xmm0    # B[i]
    addsd 8(%rcx, %r9, 8), %xmm0   # B[i+1]
    
    # Divide by 3.0 and store to A[i]
    divsd %xmm3, %xmm0
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .loop_a
    
    # Increment time step and continue
.time_loop_next:
    inc %r8
    jmp .time_loop
    
.done:
    ret

.section .rodata
.align 8
.const_3_0:
    .double 3.0
