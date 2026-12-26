.section .text
.global jacobi2d
.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# A and B are n x n matrices stored row-major.
# Updates interior points (1 <= i,j <= n-2) for tsteps iterations.
# Kernel: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
#         A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])

jacobi2d:
    # Register allocation:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    # %r8  = n_vec = n / 4 (number of 256-bit vectors per row)
    # %r9  = row_stride_A = n * 8
    # %r10 = row_stride_B = n * 8
    # %r11 = tmp
    # %r12 = tsteps counter
    # %r13 = ymm_zero (not used, use xorps)
    # %r14 = n_mod4 (remainder elements per row)
    # %r15 = tmp

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12            # tsteps
    movq    %rsi, %r15            # n
    movq    %rdx, %rbx            # A
    movq    %rcx, %rbp            # B

    # Precompute constants
    movq    %r15, %r8
    shrq    $2, %r8               # n_vec = n / 4
    imulq   $8, %r15, %r9         # row_stride_A = n * 8
    movq    %r9, %r10             # row_stride_B = n * 8
    movq    %r15, %r14
    andq    $3, %r14              # n_mod4 = n % 4

    vmovss  .LC0(%rip), %xmm0     # load 0.2
    vbroadcastss %xmm0, %ymm0     # ymm0 = {0.2, 0.2, 0.2, 0.2}

.outer_loop:
    testq   %r12, %r12
    jz      .end_outer

    # --- Compute B from A ---
    # Iterate rows i = 1 to n-2
    movq    $1, %r11              # i = 1
    addq    %r9, %rbx             # A + 1 * row_stride (pointer to row 1)
    addq    %r10, %rbp            # B + 1 * row_stride (pointer to row 1)

.row_loop_b:
    # Pointers for current row i:
    # %rbx = A + i*n
    # %rbp = B + i*n
    # Load row i-1, i, i+1 of A
    # Process vectorized part (j = 1 to n-2, step 4)

    movq    %r8, %r13             # vec counter = n_vec
    xorl    %eax, %eax            # j_offset = 0 (index within row, 0-based)

.vec_loop_b:
    testq   %r13, %r13
    jz      .scalar_loop_b

    # Load A[i-1][j:j+3]
    vmovupd -%r9(%rbx, %rax, 8), %ymm1
    # Load A[i][j-1:j+2] (center left)
    vmovupd -8(%rbx, %rax, 8), %ymm2
    # Load A[i][j:j+3] (center)
    vmovupd (%rbx, %rax, 8), %ymm3
    # Load A[i][j+1:j+4] (center right)
    vmovupd 8(%rbx, %rax, 8), %ymm4
    # Load A[i+1][j:j+3]
    vmovupd %r9(%rbx, %rax, 8), %ymm5

    # Sum = center + left + right + up + down
    vaddpd  %ymm2, %ymm3, %ymm6   # center + left
    vaddpd  %ymm4, %ymm6, %ymm6   # + right
    vaddpd  %ymm1, %ymm6, %ymm6   # + up
    vaddpd  %ymm5, %ymm6, %ymm6   # + down

    # Multiply by 0.2
    vmulpd  %ymm0, %ymm6, %ymm6

    # Store to B[i][j:j+3]
    vmovupd %ymm6, (%rbp, %rax, 8)

    addq    $4, %rax
    decq    %r13
    jmp     .vec_loop_b

.scalar_loop_b:
    # Handle remainder elements (j = n_vec*4 + 1 to n-2)
    # Total interior columns = n - 2.
    # Vectorized covered: n_vec * 4 elements starting at j=1.
    # Next j index = 1 + n_vec*4.
    leaq    1(%rax), %r11         # j = 1 + offset (rax is multiple of 4)
    movq    %r15, %r13
    subq    $2, %r13              # n - 2 (last interior index)
.scalar_inner_b:
    cmpq    %r13, %r11
    jg      .next_row_b

    # Scalar computation for B[i][j]
    vmovsd  (%rbx, %r11, 8), %xmm1        # center
    vmovsd  -8(%rbx, %r11, 8), %xmm2      # left
    vmovsd  8(%rbx, %r11, 8), %xmm3       # right
    vmovsd  -%r9(%rbx, %r11, 8), %xmm4    # up
    vmovsd  %r9(%rbx, %r11, 8), %xmm5     # down

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp, %r11, 8)

    incq    %r11
    jmp     .scalar_inner_b

.next_row_b:
    incq    %r11            # i++
    addq    %r9, %rbx       # A += row_stride
    addq    %r10, %rbp      # B += row_stride
    cmpq    %r15, %r11
    jne     .row_loop_b     # while i < n-1 (i <= n-2)

    # --- Compute A from B ---
    # Restore pointers to row 1
    subq    %r9, %rbx       # A back to row 1? Wait.
    # After B loop: %rbx points to A + (n-1)*n? No.
    # Loop condition: i from 1 to n-2 inclusive.
    # Start: %rbx = A + n (row 1).
    # End of loop: i = n-1, %rbx = A + (n-1)*n (row n-1, which is border).
    # We need to reset to row 1 for A computation.
    subq    %r9, %rbx       # A points to row n-2? Let's trace.
    # i=1: rbx = A+n. End body: rbx += n -> A+2n. i=2.
    # ...
    # i=n-2: rbx = A+(n-2)n. End body: rbx += n -> A+(n-1)n. i=n-1. Loop exits.
    # So rbx = A + (n-1)*n (last row, border).
    # We need A + n (row 1).
    movq    %rdx, %rbx      # Reset A to base
    addq    %r9, %rbx       # A + row_stride (row 1)

    movq    %rcx, %rbp      # Reset B to base
    addq    %r10, %rbp      # B + row_stride (row 1)

    movq    $1, %r11        # i = 1

.row_loop_a:
    movq    %r8, %r13       # vec counter
    xorl    %eax, %eax      # j_offset

.vec_loop_a:
    testq   %r13, %r13
    jz      .scalar_loop_a

    # Load B[i-1][j:j+3]
    vmovupd -%r10(%rbp, %rax, 8), %ymm1
    # Load B[i][j-1:j+2]
    vmovupd -8(%rbp, %rax, 8), %ymm2
    # Load B[i][j:j+3]
    vmovupd (%rbp, %rax, 8), %ymm3
    # Load B[i][j+1:j+4]
    vmovupd 8(%rbp, %rax, 8), %ymm4
    # Load B[i+1][j:j+3]
    vmovupd %r10(%rbp, %rax, 8), %ymm5

    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm1, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmulpd  %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%rbx, %rax, 8)

    addq    $4, %rax
    decq    %r13
    jmp     .vec_loop_a

.scalar_loop_a:
    leaq    1(%rax), %r11
    movq    %r15, %r13
    subq    $2, %r13
.scalar_inner_a:
    cmpq    %r13, %r11
    jg      .next_row_a

    vmovsd  (%rbp, %r11, 8), %xmm1
    vmovsd  -8(%rbp, %r11, 8), %xmm2
    vmovsd  8(%rbp, %r11, 8), %xmm3
    vmovsd  -%r10(%rbp, %r11, 8), %xmm4
    vmovsd  %r10(%rbp, %r11, 8), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx, %r11, 8)

    incq    %r11
    jmp     .scalar_inner_a

.next_row_a:
    incq    %r11
    addq    %r9, %rbx
    addq    %r10, %rbp
    cmpq    %r15, %r11
    jne     .row_loop_a

    decq    %r12
    jmp     .outer_loop

.end_outer:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 16
.LC0:
    .long 0x3ccccccd        # 0.2 in single precision (0x3E4CCCCD) -> wait
    # 0.2 float: sign 0, exp 124 (0x7C), mantissa 0x4CCCCD -> 0x3E4CCCCD
    .long 0x3e4ccccd

.size jacobi2d, .-jacobi2d
