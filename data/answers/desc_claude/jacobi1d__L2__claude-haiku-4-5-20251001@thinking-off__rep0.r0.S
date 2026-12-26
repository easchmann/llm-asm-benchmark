.globl jacobi1d
.align 16
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    test %rdi, %rdi
    jle .L_done
    test %rsi, %rsi
    jle .L_done
    
    # Check if n < 3
    cmp $3, %rsi
    jl .L_done
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Load constant 1/3 for division
    movsd .L_one_third(%rip), %xmm7
    
.L_tstep_loop:
    # First half: B_i = (A_{i-1} + A_i + A_{i+1}) / 3
    mov $1, %rbx          # rbx = i, starting from 1
    
.L_b_loop:
    cmp %r13, %rbx
    jge .L_b_loop_end
    cmp $1, %r13
    jle .L_b_loop_end
    
    # Load A[i-1], A[i], A[i+1]
    mov %rbx, %rax
    dec %rax
    movsd (%r14, %rax, 8), %xmm0    # A[i-1]
    
    movsd (%r14, %rbx, 8), %xmm1    # A[i]
    
    mov %rbx, %rax
    inc %rax
    cmp %r13, %rax
    jge .L_b_boundary_check
    movsd (%r14, %rax, 8), %xmm2    # A[i+1]
    jmp .L_b_compute
    
.L_b_boundary_check:
    # If i+1 >= n, we're at boundary - don't write
    mov %rbx, %rax
    inc %rax
    cmp %r13, %rax
    jge .L_b_next
    
.L_b_compute:
    addsd %xmm1, %xmm0               # xmm0 = A[i-1] + A[i]
    addsd %xmm2, %xmm0               # xmm0 = A[i-1] + A[i] + A[i+1]
    mulsd %xmm7, %xmm0               # xmm0 = (A[i-1] + A[i] + A[i+1]) / 3
    
    movsd %xmm0, (%r15, %rbx, 8)     # B[i] = result
    
.L_b_next:
    inc %rbx
    cmp %r13, %rbx
    jl .L_b_loop
    
.L_b_loop_end:
    
    # Second half: A_i = (B_{i-1} + B_i + B_{i+1}) / 3
    mov $1, %rbx          # rbx = i, starting from 1
    
.L_a_loop:
    cmp %r13, %rbx
    jge .L_a_loop_end
    
    # Load B[i-1], B[i], B[i+1]
    mov %rbx, %rax
    dec %rax
    movsd (%r15, %rax, 8), %xmm0    # B[i-1]
    
    movsd (%r15, %rbx, 8), %xmm1    # B[i]
    
    mov %rbx, %rax
    inc %rax
    cmp %r13, %rax
    jge .L_a_boundary_check
    movsd (%r15, %rax, 8), %xmm2    # B[i+1]
    jmp .L_a_compute
    
.L_a_boundary_check:
    # If i+1 >= n, we're at boundary
    mov %rbx, %rax
    inc %rax
    cmp %r13, %rax
    jge .L_a_next
    
.L_a_compute:
    addsd %xmm1, %xmm0               # xmm0 = B[i-1] + B[i]
    addsd %xmm2, %xmm0               # xmm0 = B[i-1] + B[i] + B[i+1]
    mulsd %xmm7, %xmm0               # xmm0 = (B[i-1] + B[i] + B[i+1]) / 3
    
    movsd %xmm0, (%r14, %rbx, 8)     # A[i] = result
    
.L_a_next:
    inc %rbx
    cmp %r13, %rbx
    jl .L_a_loop
    
.L_a_loop_end:
    
    dec %r12              # tsteps--
    jg .L_tstep_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.L_one_third:
    .double 0.3333333333333333
