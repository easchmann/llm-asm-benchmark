.globl jacobi2d
jacobi2d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jle .done
    
    # Main loop over time steps
.tstep_loop:
    # First: Compute B from A
    # B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
    
    mov $1, %r9         # i = 1
.compute_B_i_loop:
    mov %rsi, %r11      # r11 = n
    dec %r11            # r11 = n-1
    cmp %r11, %r9       # if i >= n-1, exit i loop
    jge .compute_A_start
    
    mov $1, %r10        # j = 1
.compute_B_j_loop:
    mov %rsi, %r11      # r11 = n
    dec %r11            # r11 = n-1
    cmp %r11, %r10      # if j >= n-1, exit j loop
    jge .compute_B_i_next
    
    # Load A[i,j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rdx, %rax, 8), %xmm0
    
    # Load A[i,j-1]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%rdx, %rax, 8), %xmm1
    
    # Load A[i,j+1]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%rdx, %rax, 8), %xmm2
    
    # Load A[i+1,j]
    mov %r9, %rax
    add $1, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rdx, %rax, 8), %xmm3
    
    # Load A[i-1,j]
    mov %r9, %rax
    sub $1, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rdx, %rax, 8), %xmm4
    
    # Sum: xmm0 += xmm1 + xmm2 + xmm3 + xmm4
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd .const_0_2(%rip), %xmm0
    
    # Store B[i,j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd %xmm0, (%rcx, %rax, 8)
    
    inc %r10
    jmp .compute_B_j_loop
    
.compute_B_i_next:
    inc %r9
    jmp .compute_B_i_loop

.compute_A_start:
    # Second: Compute A from B
    # A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
    
    mov $1, %r9         # i = 1
.compute_A_i_loop:
    mov %rsi, %r11      # r11 = n
    dec %r11            # r11 = n-1
    cmp %r11, %r9       # if i >= n-1, exit i loop
    jge .tstep_next
    
    mov $1, %r10        # j = 1
.compute_A_j_loop:
    mov %rsi, %r11      # r11 = n
    dec %r11            # r11 = n-1
    cmp %r11, %r10      # if j >= n-1, exit j loop
    jge .compute_A_i_next
    
    # Load B[i,j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm0
    
    # Load B[i,j-1]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%rcx, %rax, 8), %xmm1
    
    # Load B[i,j+1]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%rcx, %rax, 8), %xmm2
    
    # Load B[i+1,j]
    mov %r9, %rax
    add $1, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm3
    
    # Load B[i-1,j]
    mov %r9, %rax
    sub $1, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm4
    
    # Sum: xmm0 += xmm1 + xmm2 + xmm3 + xmm4
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd .const_0_2(%rip), %xmm0
    
    # Store A[i,j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd %xmm0, (%rdx, %rax, 8)
    
    inc %r10
    jmp .compute_A_j_loop
    
.compute_A_i_next:
    inc %r9
    jmp .compute_A_i_loop

.tstep_next:
    dec %rdi
    jnz .tstep_loop

.done:
    ret

.section .rodata
.const_0_2:
    .double 0.2
