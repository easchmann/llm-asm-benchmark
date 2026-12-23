.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jle .done
    
    # Check if n < 3
    cmp $3, %rsi
    jl .done
    
    # r9 = n - 1 (upper bound for inner loops)
    mov %rsi, %r9
    dec %r9
    
    # Outer loop for tsteps
.tstep_loop:
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %r8  # i = 1
    
.loop1:
    cmp %r9, %r8
    jge .loop1_done
    
    mov %r8, %r10
    shl $3, %r10  # r10 = i * 8 (offset into array)
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd -8(%rdx, %r10), %xmm0  # xmm0 = A[i-1]
    addsd (%rdx, %r10), %xmm0    # xmm0 += A[i]
    addsd 8(%rdx, %r10), %xmm0   # xmm0 += A[i+1]
    divsd .LC0(%rip), %xmm0      # xmm0 /= 3.0
    movsd %xmm0, (%rcx, %r10)    # B[i] = xmm0
    
    inc %r8
    jmp .loop1
    
.loop1_done:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %r8  # i = 1
    
.loop2:
    cmp %r9, %r8
    jge .loop2_done
    
    mov %r8, %r10
    shl $3, %r10  # r10 = i * 8
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd -8(%rcx, %r10), %xmm0  # xmm0 = B[i-1]
    addsd (%rcx, %r10), %xmm0    # xmm0 += B[i]
    addsd 8(%rcx, %r10), %xmm0   # xmm0 += B[i+1]
    divsd .LC0(%rip), %xmm0      # xmm0 /= 3.0
    movsd %xmm0, (%rdx, %r10)    # A[i] = xmm0
    
    inc %r8
    jmp .loop2
    
.loop2_done:
    dec %rdi
    jnz .tstep_loop
    
.done:
    ret

.section .rodata
.LC0:
    .double 3.0
