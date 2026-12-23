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
    # %rdi = tsteps (input), later tsteps counter
    # %rsi = n (input), later n
    # %rdx = A (input), later base_A
    # %rcx = B (input), later base_B
    # %r8  = n_vec = n / 4 (number of 256-bit vectors per row)
    # %r9  = row_stride = n * 8
    # %r10 = n_minus_2 = n - 2
    # %r11 = loop counters (i, j)
    # %r12 = tsteps counter
    # %r13 = vector loop counter
    # %r14 = n_mod4 (remainder elements per row)
    # %r15 = n (preserved)
    # %rbx = base_A
    # %rbp = base_B

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12            # tsteps
    movq    %rsi, %r15            # n
    movq    %rdx, %rbx            # base_A
    movq    %rcx, %rbp            # base_B

    # Precompute constants
    movq    %r15, %r8
    shrq    $2, %r8               # n_vec = n / 4
    imulq   $8, %r15, %r9         # row_stride = n * 8
    movq    %r15, %r10
    subq    $2, %r10              # n_minus_2 = n - 2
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
    leaq    (%rbx,%r9), %rsi      # A_row = A + row_stride (row 1)
    leaq    (%rbp,%r9), %rdi      # B_row = B + row_stride (row 1)

.row_loop_b:
    # %rsi = A + i*n
    # %rdi = B + i*n
    # Process vectorized part (j = 1 to n-2, step 4)
    movq    %r8, %r13             # vec counter = n_vec
    xorl    %eax, %eax            # j_offset = 0 (byte offset = 0, 32, 64...)

.vec_loop_b:
    testq   %r13, %r13
    jz      .scalar_loop_b

    # Byte offset in %rax. Address = base + %rax.
    # Load A[i-1][j:j+3]  (up)
    vmovupd -%r9(%rsi, %rax), %ymm1
    # Load A[i][j-1:j+2] (left)
    vmovupd -8(%rsi, %rax), %ymm2
    # Load A[i][j:j+3]   (center)
    vmovupd (%rsi, %rax), %ymm3
    # Load A[i][j+1:j+4] (right)
    vmovupd 8(%rsi, %rax), %ymm4
    # Load A[i+1][j:j+3] (down)
    vmovupd %r9(%rsi, %rax), %ymm5

    # Sum = center + left + right + up + down
    vaddpd  %ymm2, %ymm3, %ymm6   # center + left
    vaddpd  %ymm4, %ymm6, %ymm6   # + right
    vaddpd  %ymm1, %ymm6, %ymm6   # + up
    vaddpd  %ymm5, %ymm6, %ymm6   # + down

    # Multiply by 0.2
    vmulpd  %ymm0, %ymm6, %ymm6

    # Store to B[i][j:j+3]
    vmovupd %ymm6, (%rdi, %rax)

    addq    $32, %rax             # next 4 doubles (32 bytes)
    decq    %r13
    jmp     .vec_loop_b

.scalar_loop_b:
    # Handle remainder elements (j = 1 + n_vec*4 to n-2)
    # j index = 1 + (rax / 8)
    leaq    1(,%rax,8), %r11      # %r11 = j index (1 + byte_offset/8)
    # %r10 = n - 2 (last interior index)
.scalar_inner_b:
    cmpq    %r10, %r11
    jg      .next_row_b

    # Scalar computation for B[i][j]
    vmovsd  (%rsi,%r11,8), %xmm1        # center
    vmovsd  -8(%rsi,%r11,8), %xmm2      # left
    vmovsd  8(%rsi,%r11,8), %xmm3       # right
    vmovsd  -%r9(%rsi,%r11,8), %xmm4    # up
    vmovsd  %r9(%rsi,%r11,8), %xmm5     # down

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r11,8)

    incq    %r11
    jmp     .scalar_inner_b

.next_row_b:
    incq    %r11            # i++ (r11 was last j, reuse for i)
    addq    %r9, %rsi       # A_row += row_stride
    addq    %r9, %rdi       # B_row += row_stride
    cmpq    %r15, %r11      # while i < n-1 (i <= n-2)
    jne     .row_loop_b

    # --- Compute A from B ---
    # Restore pointers to row 1
    leaq    (%rbx,%r9), %rsi      # A_row = A + row_stride (row 1)
    leaq    (%rbp,%r9), %rdi      # B_row = B + row_stride (row 1)
    movq    $1, %r11              # i = 1

.row_loop_a:
    movq    %r8, %r13             # vec counter
    xorl    %eax, %eax            # j_offset = 0

.vec_loop_a:
    testq   %r13, %r13
    jz      .scalar_loop_a

    # Load B[i-1][j:j+3]  (up)
    vmovupd -%r9(%rdi, %rax), %ymm1
    # Load B[i][j-1:j+2] (left)
    vmovupd -8(%rdi, %rax), %ymm2
    # Load B[i][j:j+3]   (center)
    vmovupd (%rdi, %rax), %ymm3
    # Load B[i][j+1:j+4] (right)
    vmovupd 8(%rdi, %rax), %ymm4
    # Load B[i+1][j:j+3] (down)
    vmovupd %r9(%rdi, %rax), %ymm5

    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm1, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmulpd  %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%rsi, %rax)

    addq    $32, %rax
    decq    %r13
    jmp     .vec_loop_a

.scalar_loop_a:
    leaq    1(,%rax,8), %r11      # j index
    # %r10 = n - 2
.scalar_inner_a:
    cmpq    %r10, %r11
    jg      .next_row_a

    vmovsd  (%rdi,%r11,8), %xmm1
    vmovsd  -8(%rdi,%r11,8), %xmm2
    vmovsd  8(%rdi,%r11,8), %xmm3
    vmovsd  -%r9(%rdi,%r11,8), %xmm4
    vmovsd  %r9(%rdi,%r11,8), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r11,8)

    incq    %r11
    jmp     .scalar_inner_a

.next_row_a:
    incq    %r11
    addq    %r9, %rsi
    addq    %r9, %rdi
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
    .long 0x3e4ccccd        # 0.2 in single precision (IEEE 754)

.size jacobi2d, .-jacobi2d

