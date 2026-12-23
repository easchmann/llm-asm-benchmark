    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save arguments in callee-saved regs (except rsi which we'll need often)
    movq %rdi, %r15        # tsteps
    movq %rsi, %rbx        # n
    movq %rdx, %r13        # A base
    movq %rcx, %r14        # B base

    # If tsteps == 0, just return
    testq %r15, %r15
    jz .L_done

    # Compute constants: 0.2 in xmm/ymm
    movq $0x3FC999999999999A, %rax   # double 0.2
    movq %rax, -8(%rsp)
    vmovsd -8(%rsp), %xmm0           # scalar 0.2
    vbroadcastsd %xmm0, %ymm0        # vector of 0.2 for AVX2

    # Row stride in bytes = n * 8
    leaq (,%rbx,8), %r12             # r12 = n*8 (row stride in bytes)

    # Main time-step loop
    movq $0, %rdi                    # time counter (repurpose rdi as loop var)
.L_time_loop:
    cmpq %r15, %rdi
    jge .L_done_time_loop

    # ---------- Step 1: Compute B from A ----------
    # Row i from 1 to n-2 inclusive
    movq $1, %r8                     # i = 1

.L_row_loop_A_to_B:
    # Stop if i > n-2
    leaq -2(%rbx), %rax              # n-2
    cmpq %rax, %r8
    jg .L_end_row_loop_A_to_B

    # Compute pointers for this row
    # A_row = A + i*n*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r13, %rax                  # rax = A_row
    movq %rax, %r10                  # r10 = A_row

    # B_row = B + i*n*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r14, %rax                  # rax = B_row
    movq %rax, %r11                  # r11 = B_row

    # A_prev = A_row - n*8
    movq %r10, %r9
    subq %r12, %r9                   # r9 = A_prev

    # A_next = A_row + n*8
    leaq (%r10,%r12), %rax           # rax = A_next

    # Column loop: j from 1 to n-2, vectorized 4 at a time
    # j in bytes: column index * 8. We'll use byte offsets.
    movq $8, %rsi                    # j_offset = 8 (byte offset for col 1)
    movq %rbx, %rcx                  # use rcx for n (we no longer need base B)
    # But we still need n*8 in r12; keep it.
    
    # Compute max column byte offset for interior right edge: (n-2)*8 = n*8 - 16
    leaq -16(%r12), %rbp             # max_offset = n*8 - 16 (for j = n-2)
    
.L_col_loop_A_to_B:
    cmpq %rbp, %rsi
    jg .L_col_remainder_A_to_B

    # ---- Process 4 doubles at j_offset = rsi (columns j, j+1, j+2, j+3)
    # Load A_cur = [A_row + rsi, .. + rsi+24]
    vmovupd (%r10,%rsi), %ymm1       # A[i][j..j+3]
    
    # Load A_left = A_row + rsi - 8
    leaq -8(%r10,%rsi), %rax
    vmovupd (%rax), %ymm2            # A[i][j-1..j+2]
    
    # Load A_right = A_row + rsi + 8
    leaq 8(%r10,%rsi), %rax
    vmovupd (%rax), %ymm3            # A[i][j+1..j+4]
    
    # Load A_up = A_prev + rsi
    vmovupd (%r9,%rsi), %ymm4        # A[i-1][j..j+3]
    
    # Load A_down = A_next + rsi
    vmovupd (%rax, %r12, 1), %ymm5   # A_next + rsi (since rax = r10+rsi+8, but we need r10+rsi + n*8)
    # Actually better: compute A_next + rsi = (r10 + r12) + rsi
    # We have r10 and r12, so use leaq
    movq %r10, %rax
    addq %r12, %rax
    addq %rsi, %rax
    vmovupd (%rax), %ymm5            # A[i+1][j..j+3]
    
    # Sum: ymm1 = A_cur + A_left + A_right + A_up + A_down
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
    jmp .L_col_loop_A_to_B

.L_col_remainder_A_to_B:
    # Scalar loop for remaining columns (at most 3)
    # rsi is the current byte offset for column index j
    # Actually we need to loop from rsi/8 (column index) to n-2 inclusive
    # Compute j = rsi/8
    shrq $3, %rsi                    # rsi = current j (column index)
    
.L_scalar_col_A_to_B:
    # Check if j <= n-2
    leaq -2(%rbx), %rax              # n-2
    cmpq %rax, %rsi
    jg .L_end_scalar_col_A_to_B
    
    # Compute byte offset for column j
    leaq (%rsi,%rsi,4), %rax         # 5*j
    leaq (%rsi,%rax,8), %rax         # j*40? No, we want j*8
    # Better: just use imulq
    movq %rsi, %rax
    imulq $8, %rax                   # j*8
    
    # Load scalar values (using movsd)
    movsd (%r10,%rax), %xmm1         # A[i][j]
    addsd -8(%r10,%rax), %xmm1       # + A[i][j-1]
    addsd 8(%r10,%rax), %xmm1        # + A[i][j+1]
    addsd (%r9,%rax), %xmm1          # + A[i-1][j]
    # A_next + rax : compute pointer
    movq %r10, %rcx
    addq %r12, %rcx
    movsd (%rcx,%rax), %xmm2         # A[i+1][j]
    addsd %xmm2, %xmm1
    
    # Multiply by 0.2 (scalar)
    mulsd %xmm0, %xmm1
    
    # Store to B
    movsd %xmm1, (%r11,%rax)
    
    incq %rsi
    jmp .L_scalar_col_A_to_B

.L_end_scalar_col_A_to_B:
    # Next row
    incq %r8
    jmp .L_row_loop_A_to_B

.L_end_row_loop_A_to_B:

    # ---------- Step 2: Compute A from B ----------
    # Row i from 1 to n-2 inclusive
    movq $1, %r8                     # i = 1

.L_row_loop_B_to_A:
    leaq -2(%rbx), %rax
    cmpq %rax, %r8
    jg .L_end_row_loop_B_to_A

    # Compute pointers for this row
    movq %r8, %rax
    imulq %r12, %rax
    addq %r13, %rax                  # rax = A_row (destination)
    movq %rax, %r10                  # r10 = A_row

    movq %r8, %rax
    imulq %r12, %rax
    addq %r14, %rax                  # rax = B_row (source)
    movq %rax, %r11                  # r11 = B_row

    # B_prev = B_row - n*8
    movq %r11, %r9
    subq %r12, %r9                   # r9 = B_prev

    # B_next = B_row + n*8
    leaq (%r11,%r12), %rax           # rax = B_next

    # Column loop: j from 1 to n-2, vectorized 4 at a time
    movq $8, %rsi                    # j_offset = 8
    leaq -16(%r12), %rbp             # max_offset = n*8 - 16

.L_col_loop_B_to_A:
    cmpq %rbp, %rsi
    jg .L_col_remainder_B_to_A

    # Load B_cur, B_left, B_right, B_up, B_down
    vmovupd (%r11,%rsi), %ymm1       # B[i][j..j+3]
    
    leaq -8(%r11,%rsi), %rax
    vmovupd (%rax), %ymm2            # B[i][j-1..j+2]
    
    leaq 8(%r11,%rsi), %rax
    vmovupd (%rax), %ymm3            # B[i][j+1..j+4]
    
    vmovupd (%r9,%rsi), %ymm4        # B[i-1][j..j+3]
    
    movq %r11, %rax
    addq %r12, %rax
    addq %rsi, %rax
    vmovupd (%rax), %ymm5            # B[i+1][j..j+3]
    
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    
    vmovupd %ymm1, (%r10,%rsi)       # Store to A
    
    addq $32, %rsi
    jmp .L_col_loop_B_to_A

.L_col_remainder_B_to_A:
    shrq $3, %rsi                    # j = byte_offset/8
    
.L_scalar_col_B_to_A:
    leaq -2(%rbx), %rax
    cmpq %rax, %rsi
    jg .L_end_scalar_col_B_to_A
    
    movq %rsi, %rax
    imulq $8, %rax                   # j*8
    
    movsd (%r11,%rax), %xmm1         # B[i][j]
    addsd -8(%r11,%rax), %xmm1
    addsd 8(%r11,%rax), %xmm1
    addsd (%r9,%rax), %xmm1          # B[i-1][j]
    movq %r11, %rcx
    addq %r12, %rcx
    movsd (%rcx,%rax), %xmm2         # B[i+1][j]
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, (%r10,%rax)         # Store to A
    
    incq %rsi
    jmp .L_scalar_col_B_to_A

.L_end_scalar_col_B_to_A:
    incq %r8
    jmp .L_row_loop_B_to_A

.L_end_row_loop_B_to_A:

    # Increment time step counter
    incq %rdi
    jmp .L_time_loop

.L_done_time_loop:

.L_done:
    # Restore callee-saved registers
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
.size jacobi2d, .-jacobi2d
