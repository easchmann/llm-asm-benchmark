.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jle .done
    
.tstep_loop:
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # for i from 1 to n-2
    
    mov $1, %r8      # i = 1
    mov %rsi, %r9
    dec %r9          # n-1 (loop until i >= n-1)
    
.first_loop:
    cmp %r9, %r8
    jge .second_loop_start
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %rax
    dec %rax
    movsd (%rdx, %rax, 8), %xmm0  # A[i-1]
    
    movsd (%rdx, %r8, 8), %xmm1   # A[i]
    
    mov %r8, %rax
    inc %rax
    movsd (%rdx, %rax, 8), %xmm2  # A[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    movsd .div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%rcx, %r8, 8)
    
    inc %r8
    jmp .first_loop

.second_loop_start:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # for i from 1 to n-2
    
    mov $1, %r8      # i = 1
    
.second_loop:
    cmp %r9, %r8
    jge .tstep_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %rax
    dec %rax
    movsd (%rcx, %rax, 8), %xmm0  # B[i-1]
    
    movsd (%rcx, %r8, 8), %xmm1   # B[i]
    
    mov %r8, %rax
    inc %rax
    movsd (%rcx, %rax, 8), %xmm2  # B[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    movsd .div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r8
    jmp .second_loop

.tstep_done:
    dec %rdi
    jnz .tstep_loop
    
.done:
    ret

.section .rodata
.div3:
    .double 3.0
