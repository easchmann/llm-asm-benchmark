.globl jacobi1d
jacobi1d:
    push %rbp
    mov %rsp, %rbp
    
    # Precompute address of 3.0 and n-1
    lea jacobi1d_div3(%rip), %rax
    mov %rsi, %r11
    dec %r11         # r11 = n - 1
    
    # Time loop
    xor %r8, %r8      # t = 0
.jacobi_time_loop:
    cmp %rdi, %r8
    jge .jacobi_done
    
    # First phase: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r9       # i = 1
.jacobi_loop_b:
    cmp %r11, %r9
    jge .jacobi_switch_phase
    
    # Load A[i-1], A[i], A[i+1] and sum
    movsd -8(%rdx, %r9, 8), %xmm0
    addsd (%rdx, %r9, 8), %xmm0
    addsd 8(%rdx, %r9, 8), %xmm0
    
    # Divide by 3.0
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .jacobi_loop_b
    
.jacobi_switch_phase:
    # Second phase: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r9       # i = 1
.jacobi_loop_a:
    cmp %r11, %r9
    jge .jacobi_next_timestep
    
    # Load B[i-1], B[i], B[i+1] and sum
    movsd -8(%rcx, %r9, 8), %xmm0
    addsd (%rcx, %r9, 8), %xmm0
    addsd 8(%rcx, %r9, 8), %xmm0
    
    # Divide by 3.0
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .jacobi_loop_a
    
.jacobi_next_timestep:
    inc %r8
    jmp .jacobi_time_loop
    
.jacobi_done:
    pop %rbp
    ret

.data
.align 8
jacobi1d_div3:
    .double 3.0
