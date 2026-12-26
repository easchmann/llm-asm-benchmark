.globl jacobi1d
.align 16
jacobi1d:
    # Arguments:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    
    # Handle case where n <= 2 (no interior points)
    cmp $3, %r13
    jl .L_done
    
    # Check if tsteps <= 0
    cmp $0, %r12
    jle .L_done
    
    # rcx is already B, rdx is already A
    # We'll use: rdx = A, rcx = B
    # rsi = i (iterator)
    
    xor %r8, %r8          # r8 = tstep counter
    
.L_tstep_loop:
    cmp %r12, %r8
    jge .L_done
    
    # Check if this is even or odd step
    mov %r8, %r9
    and $1, %r9           # r9 = tstep % 2
    
    cmp $0, %r9
    je .L_even_step       # if even, compute A->B, then B->A
    jmp .L_odd_step       # if odd, compute B->A, then A->B
    
.L_even_step:
    # Compute B_i = (A_{i-1} + A_i + A_{i+1}) / 3 for 1 <= i <= n-2
    mov $1, %rsi
    
.L_loop_b_even:
    mov %r13, %rax
    sub $2, %rax          # n - 2
    cmp %rsi, %rax
    jl .L_after_b_even
    
    # Load A[i-1], A[i], A[i+1]
    mov %rsi, %rax
    sub $1, %rax
    movsd (%rdx,%rax,8), %xmm0   # A[i-1]
    movsd (%rdx,%rsi,8), %xmm1   # A[i]
    mov %rsi, %rax
    add $1, %rax
    movsd (%rdx,%rax,8), %xmm2   # A[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0           # sum = A[i-1] + A[i] + A[i+1]
    
    movsd .L_const_third(%rip), %xmm1
    mulsd %xmm1, %xmm0           # sum / 3
    
    movsd %xmm0, (%rcx,%rsi,8)   # B[i] = result
    
    add $1, %rsi
    jmp .L_loop_b_even
    
.L_after_b_even:
    # Compute A_i = (B_{i-1} + B_i + B_{i+1}) / 3 for 1 <= i <= n-2
    mov $1, %rsi
    
.L_loop_a_even:
    mov %r13, %rax
    sub $2, %rax
    cmp %rsi, %rax
    jl .L_after_a_even
    
    # Load B[i-1], B[i], B[i+1]
    mov %rsi, %rax
    sub $1, %rax
    movsd (%rcx,%rax,8), %xmm0   # B[i-1]
    movsd (%rcx,%rsi,8), %xmm1   # B[i]
    mov %rsi, %rax
    add $1, %rax
    movsd (%rcx,%rax,8), %xmm2   # B[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0           # sum = B[i-1] + B[i] + B[i+1]
    
    movsd .L_const_third(%rip), %xmm1
    mulsd %xmm1, %xmm0           # sum / 3
    
    movsd %xmm0, (%rdx,%rsi,8)   # A[i] = result
    
    add $1, %rsi
    jmp .L_loop_a_even
    
.L_after_a_even:
    add $1, %r8
    jmp .L_tstep_loop
    
.L_odd_step:
    # Compute B_i = (A_{i-1} + A_i + A_{i+1}) / 3 for 1 <= i <= n-2
    mov $1, %rsi
    
.L_loop_b_odd:
    mov %r13, %rax
    sub $2, %rax
    cmp %rsi, %rax
    jl .L_after_b_odd
    
    # Load A[i-1], A[i], A[i+1]
    mov %rsi, %rax
    sub $1, %rax
    movsd (%rdx,%rax,8), %xmm0   # A[i-1]
    movsd (%rdx,%rsi,8), %xmm1   # A[i]
    mov %rsi, %rax
    add $1, %rax
    movsd (%rdx,%rax,8), %xmm2   # A[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0           # sum = A[i-1] + A[i] + A[i+1]
    
    movsd .L_const_third(%rip), %xmm1
    mulsd %xmm1, %xmm0           # sum / 3
    
    movsd %xmm0, (%rcx,%rsi,8)   # B[i] = result
    
    add $1, %rsi
    jmp .L_loop_b_odd
    
.L_after_b_odd:
    # Compute A_i = (B_{i-1} + B_i + B_{i+1}) / 3 for 1 <= i <= n-2
    mov $1, %rsi
    
.L_loop_a_odd:
    mov %r13, %rax
    sub $2, %rax
    cmp %rsi, %rax
    jl .L_after_a_odd
    
    # Load B[i-1], B[i], B[i+1]
    mov %rsi, %rax
    sub $1, %rax
    movsd (%rcx,%rax,8), %xmm0   # B[i-1]
    movsd (%rcx,%rsi,8), %xmm1   # B[i]
    mov %rsi, %rax
    add $1, %rax
    movsd (%rcx,%rax,8), %xmm2   # B[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0           # sum = B[i-1] + B[i] + B[i+1]
    
    movsd .L_const_third(%rip), %xmm1
    mulsd %xmm1, %xmm0           # sum / 3
    
    movsd %xmm0, (%rdx,%rsi,8)   # A[i] = result
    
    add $1, %rsi
    jmp .L_loop_a_odd
    
.L_after_a_odd:
    add $1, %r8
    jmp .L_tstep_loop
    
.L_done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.L_const_third:
    .double 0.33333333333333331
