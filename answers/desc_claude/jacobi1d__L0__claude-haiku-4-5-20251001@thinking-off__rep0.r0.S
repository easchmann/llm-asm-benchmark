.globl jacobi1d

jacobi1d:
    # Arguments (System V x86-64 calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Edge cases: if n < 3 or tsteps < 1, return immediately
    cmp $3, %rsi
    jl .return
    cmp $1, %rdi
    jl .return
    
    # rax = tsteps counter
    xor %rax, %rax
    
.tstep_loop:
    cmp %rdi, %rax
    jge .done
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # i starts at 1
    mov $1, %r8
    
.loop1:
    cmp %rsi, %r8
    jge .loop1_done
    cmp $1, %rsi
    jle .loop1_done
    
    # Check if i >= n-1
    mov %rsi, %r9
    dec %r9
    cmp %r9, %r8
    jge .loop1_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %r10
    dec %r10
    movsd (%rdx,%r10,8), %xmm0      # A[i-1]
    
    movsd (%rdx,%r8,8), %xmm1       # A[i]
    
    mov %r8, %r10
    inc %r10
    movsd (%rdx,%r10,8), %xmm2      # A[i+1]
    
    # Sum: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8
    jmp .loop1
    
.loop1_done:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # i starts at 1
    mov $1, %r8
    
.loop2:
    cmp %rsi, %r8
    jge .loop2_done
    cmp $1, %rsi
    jle .loop2_done
    
    # Check if i >= n-1
    mov %rsi, %r9
    dec %r9
    cmp %r9, %r8
    jge .loop2_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %r10
    dec %r10
    movsd (%rcx,%r10,8), %xmm0      # B[i-1]
    
    movsd (%rcx,%r8,8), %xmm1       # B[i]
    
    mov %r8, %r10
    inc %r10
    movsd (%rcx,%r10,8), %xmm2      # B[i+1]
    
    # Sum: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%rdx,%r8,8)
    
    inc %r8
    jmp .loop2
    
.loop2_done:
    inc %rax
    jmp .tstep_loop
    
.done:
.return:
    ret

.section .rodata
.LC0:
    .double 3.0
