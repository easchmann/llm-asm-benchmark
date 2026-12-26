    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save arguments in callee-saved registers
    movq %rdi, %r15        # tsteps
    movq %rsi, %rbx        # n
    movq %rdx, %r13        # A base
    movq %rcx, %r14        # B base

    # If tsteps == 0, just return
    testq %r15, %r15
    jz .L_done

    # Compute constants: 0.2 in scalar and vector registers
    movq $0x3FC999999999999A, %rax   # double 0.2
    pushq %rax
    vmovsd (%rsp), %xmm0             # scalar 0.2
    vbroadcastsd %xmm0, %ymm0        # vector of 0.2 for AVX2
    addq $8, %rsp

    # Row stride in bytes = n * 8
    leaq (,%rbx,8), %r12             # r12 = n*8 (row stride in bytes)

    # Main time-step loop
    xorq %rdi, %rdi                  # time counter = 0
.L_time_loop:
    cmpq %r15, %rdi
    jge .L_done_time_loop

    # ---------- Step 1: Compute B from A ----------
    # Row index i from 1 to n-2 inclusive
    movq $1, %r8                     # i = 1

.L_row_loop_A_to_B:
    # Check if i > n-2
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jg .L_end_row_loop_A_to_B

    # Compute A_row = A + i*n*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movq %rax, %r10                  # r10 = A_row

    # Compute B_row = B + i*n*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r14, %rax
    movq %rax, %r11                  # r11 = B_row

    # A_prev = A_row - n*8 = A + (i-1)*n*8
    movq %r10, %r9
    subq %r12, %r9                   # r9 = A_prev

    # A_next = A_row + n*8 = A + (i+1)*n*8
    movq %r10, %rcx
    addq %r12, %rcx                  # rcx = A_next

    # Process columns: j from 1 to n-2
    # Use byte offsets: start at 8 (column 1), end at (n-2)*8
    movq $8, %rsi                    # byte offset for column 1
    
    # Vectorized loop: process 4 columns at a time
    # Must have at least 4 columns: j <= n-5, so byte_offset <= (n-5)*8
    leaq -40(%r12), %rbp             # max_vector_offset = n*8 - 40 (for j = n-5)
    # Actually we need: while (byte_offset <= (n-5)*8) for 4-wide processing
    # (n-5)*8 = n*8 - 40
    
.L_col_vec_loop_A_to_B:
    cmpq %rbp, %rsi
    jg .L_col_scalar_start_A_to_B

    # Load A_cur = A_row + rsi (4 doubles)
    vmovupd (%r10,%rsi), %ymm1       # A[i][j..j+3]
    
    # Load A_left = A_row + rsi - 8 (4 doubles, shifted left)
    leaq -8(%r10,%rsi), %rax
    vmovupd (%rax), %ymm2            # A[i][j-1..j+2]
    
    # Load A_right = A_row + rsi + 8 (4 doubles, shifted right)
    leaq 8(%r10,%rsi), %rax
    vmovupd (%rax), %ymm3            # A[i][j+1..j+4]
    
    # Load A_up = A_prev + rsi (4 doubles)
    vmovupd (%r9,%rsi), %ymm4        # A[i-1][j..j+3]
    
    # Load A_down = A_next + rsi (4 doubles)
    vmovupd (%rcx,%rsi), %ymm5       # A[i+1][j..j+3]
    
    # Compute sum: ymm1 = A_cur + A_left + A_right + A_up + A_down
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    
    # Multiply by 0.2
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store to B_row + rsi
    vmovupd %ymm1, (%r11,%rsi)
    
    # Advance to next 4 columns
    addq $32, %rsi
    jmp .L_col_vec_loop_A_to_B

.L_col_scalar_start_A_to_B:
    # Convert byte offset to column index
    shrq $3, %rsi                    # rsi = current column index j

.L_col_scalar_loop_A_to_B:
    # Check if j <= n-2
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %rsi
    jg .L_end_scalar_col_A_to_B
    
    # Compute byte offset for column j
    movq %rsi, %rax
    imulq $8, %rax
    
    # Load scalar values
    movsd (%r10,%rax), %xmm1         # A[i][j]
    addsd -8(%r10,%rax), %xmm1       # + A[i][j-1]
    addsd 8(%r10,%rax), %xmm1        # + A[i][j+1]
    addsd (%r9,%rax), %xmm1          # + A[i-1][j]
    addsd (%rcx,%rax), %xmm1         # + A[i+1][j]
    
    # Multiply by 0.2
    mulsd %xmm0, %xmm1
    
    # Store to B
    movsd %xmm1, (%r11,%rax)
    
    incq %rsi
    jmp .L_col_scalar_loop_A_to_B

.L_end_scalar_col_A_to_B:
    # Next row
    incq %r8
    jmp .L_row_loop_A_to_B

.L_end_row_loop_A_to_B:

    # ---------- Step 2: Compute A from B ----------
    # Row index i from 1 to n-2 inclusive
    movq $1, %r8                     # i = 1

.L_row_loop_B_to_A:
    # Check if i > n-2
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jg .L_end_row_loop_B_to_A

    # Compute B_row = B + i*n*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r14, %rax
    movq %rax, %r11                  # r11 = B_row

    # Compute A_row = A + i*n*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movq %rax, %r10                  # r10 = A_row

    # B_prev = B_row - n*8
    movq %r11, %r9
    subq %r12, %r9                   # r9 = B_prev

    # B_next = B_row + n*8
    movq %r11, %rcx
    addq %r12, %rcx                  # rcx = B_next

    # Process columns: j from 1 to n-2
    movq $8, %rsi                    # byte offset for column 1
    
    # Vectorized loop
    leaq -40(%r12), %rbp             # max_vector_offset = n*8 - 40
    
.L_col_vec_loop_B_to_A:
    cmpq %rbp, %rsi
    jg .L_col_scalar_start_B_to_A

    # Load B_cur, B_left, B_right, B_up, B_down
    vmovupd (%r11,%rsi), %ymm1       # B[i][j..j+3]
    
    leaq -8(%r11,%rsi), %rax
    vmovupd (%rax), %ymm2            # B[i][j-1..j+2]
    
    leaq 8(%r11,%rsi), %rax
    vmovupd (%rax), %ymm3            # B[i][j+1..j+4]
    
    vmovupd (%r9,%rsi), %ymm4        # B[i-1][j..j+3]
    
    vmovupd (%rcx,%rsi), %ymm5       # B[i+1][j..j+3]
    
    # Compute sum
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    
    # Multiply by 0.2
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store to A_row + rsi
    vmovupd %ymm1, (%r10,%rsi)
    
    addq $32, %rsi
    jmp .L_col_vec_loop_B_to_A

.L_col_scalar_start_B_to_A:
    # Convert to column index
    shrq $3, %rsi                    # rsi = column index j

.L_col_scalar_loop_B_to_A:
    # Check if j <= n-2
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %rsi
    jg .L_end_scalar_col_B_to_A
    
    # Compute byte offset
    movq %rsi, %rax
    imulq $8, %rax
    
    # Load scalar values
    movsd (%r11,%rax), %xmm1         # B[i][j]
    addsd -8(%r11,%rax), %xmm1       # + B[i][j-1]
    addsd 8(%r11,%rax), %xmm1        # + B[i][j+1]
    addsd (%r9,%rax), %xmm1          # + B[i-1][j]
    addsd (%rcx,%rax), %xmm1         # + B[i+1][j]
    
    # Multiply by 0.2
    mulsd %xmm0, %xmm1
    
    # Store to A
    movsd %xmm1, (%r10,%rax)
    
    incq %rsi
    jmp .L_col_scalar_loop_B_to_A

.L_end_scalar_col_B_to_A:
    # Next row
    incq %r8
    jmp .L_row_loop_B_to_A

.L_end_row_loop_B_to_A:

    # Increment time step counter
    incq %rdi
    jmp .L_time_loop

.L_done_time_loop:

.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size jacobi2d, .-jacobi2d
