.text
.globl jacobi1d
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jle .done
    
    # Compute n-1 for loop bounds
    lea -1(%rsi), %r9
    
.time_loop:
    # First inner loop: for i from 1 to n-2, B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %r8
    
.first_inner_loop:
    cmp %r9, %r8
    jge .first_inner_done
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx, %r8, 8), %xmm0
    movsd (%rdx, %r8, 8), %xmm1
    movsd 8(%rdx, %r8, 8), %xmm2
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rcx, %r8, 8)
    
    inc %r8
    jmp .first_inner_loop
    
.first_inner_done:
    # Second inner loop: for i from 1 to n-2, A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %r8
    
.second_inner_loop:
    cmp %r9, %r8
    jge .second_inner_done
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx, %r8, 8), %xmm0
    movsd (%rcx, %r8, 8), %xmm1
    movsd 8(%rcx, %r8, 8), %xmm2
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r8
    jmp .second_inner_loop
    
.second_inner_done:
    dec %rdi
    jnz .time_loop
    
.done:
    ret

.section .rodata
.LC0:
    .double 3.0
