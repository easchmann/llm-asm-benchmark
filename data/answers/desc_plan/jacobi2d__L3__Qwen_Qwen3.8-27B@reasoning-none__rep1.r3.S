.text
.globl jacobi2d
.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8       # r8 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r12      # r12 = A base
    movq    %rcx, %r14      # r14 = B base

    # r15 = n * 8 (row stride in bytes)
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r15

    # r9 = n - 2 (number of interior elements in a row)
    leaq    -2(%r13), %r9

.Louter:
    # First pass: A -> B
    # i from 1 to n-2
    movq    $1, %rbx        # rbx = i
.Lpass1_i:
    # Compute row pointers for A and B at row i
    # A_row = A + i * n * 8
    movq    %rbx, %rax
    imulq   %r15, %rax      # rax = i * (n*8)
    leaq    (%r12, %rax), %rdx   # rdx = &A[i][0]
    leaq    (%r14, %rax), %rcx   # rcx = &B[i][0]

    # j from 1 to n-2, vectorized by 8
    # We process columns 1 through n-2 (inclusive)
    # Total columns to process: n-2 = r9

    # Compute number of full 8-element chunks and remainder
    movq    %r9, %rax
    shrq    $3, %rax        # rax = (n-2) / 8 = number of full chunks
    movq    %r9, %rcx
    andq    $7, %rcx        # rcx = (n-2) % 8 = remainder

    # Vector loop for full 8-chunks
    # j starts at 1
    movq    $1, %r11        # r11 = current column j
    testq   %rax, %rax
    jz      .Lpass1_scalar1

.Lpass1_vec:
    # Load 8 doubles for center, left, right, up, down
    # Byte offset for center column j: j * 8
    movq    %r11, %r10
    salq    $3, %r10        # r10 = j * 8

    # center: A[i][j..j+7]
    vmovapd (%rdx, %r10), %ymm0
    # left: A[i][j-1..j+6]
    leaq    -8(%r10), %r10
    vmovapd (%rdx, %r10), %ymm1
    # right: A[i][j+1..j+8]
    leaq    8(%r10), %r10
    vmovapd (%rdx, %r10), %ymm2
    # up: A[i-1][j..j+7]
    leaq    -%r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovapd (%r10, %rax), %ymm3
    # down: A[i+1][j..j+7]
    leaq    %r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovapd (%r10, %rax), %ymm4

    # Sum all five
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  .LC0(%rip), %ymm0, %ymm0

    # Store to B[i][j..j+7]
    movq    %r11, %r10
    salq    $3, %r10
    vmovapd %ymm0, (%rcx, %r10)

    # Advance j by 8
    addq    $8, %r11
    decq    %rax
    jnz     .Lpass1_vec

.Lpass1_scalar1:
    # Handle remainder (0 to 7 elements)
    # r11 currently points to the first unprocessed column
    # rcx = remainder count
    testq   %rcx, %rcx
    jz      .Lpass1_i_done

.Lpass1_scalar_loop:
    # For each scalar element at column r11:
    # B[i][r11] = 0.2 * (A[i][r11] + A[i][r11-1] + A[i][r11+1] + A[i-1][r11] + A[i+1][r11])

    # Compute byte offset
    movq    %r11, %r10
    salq    $3, %r10        # r10 = r11 * 8

    # Load center
    vmovsd  (%rdx, %r10), %xmm0
    # Load left
    leaq    -8(%r10), %r10
    vmovsd  (%rdx, %r10), %xmm1
    # Load right
    leaq    8(%r10), %r10
    vmovsd  (%rdx, %r10), %xmm2
    # Load up
    leaq    -%r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovsd  (%r10, %rax), %xmm3
    # Load down
    leaq    %r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovsd  (%r10, %rax), %xmm4

    # Sum
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    # Multiply by 0.2
    vmulsd  .LC0(%rip), %xmm0, %xmm0

    # Store
    movq    %r11, %r10
    salq    $3, %r10
    vmovsd  %xmm0, (%rcx, %r10)

    addq    $1, %r11
    decq    %rcx
    jnz     .Lpass1_scalar_loop

.Lpass1_i_done:
    addq    $1, %rbx
    leaq    -2(%r13), %r10
    cmpq    %rbx, %r10
    jle     .Lpass1_i

    # Second pass: B -> A
    movq    $1, %rbp        # rbp = i
.Lpass2_i:
    # Compute row pointers for B and A at row i
    movq    %rbp, %rax
    imulq   %r15, %rax      # rax = i * (n*8)
    leaq    (%r14, %rax), %rdx   # rdx = &B[i][0]
    leaq    (%r12, %rax), %rcx   # rcx = &A[i][0]

    # j from 1 to n-2, vectorized by 8
    movq    %r9, %rax
    shrq    $3, %rax        # rax = (n-2) / 8
    movq    %r9, %rcx
    andq    $7, %rcx        # rcx = (n-2) % 8

    movq    $1, %r11        # r11 = current column j
    testq   %rax, %rax
    jz      .Lpass2_scalar1

.Lpass2_vec:
    movq    %r11, %r10
    salq    $3, %r10        # r10 = j * 8

    # center: B[i][j..j+7]
    vmovapd (%rdx, %r10), %ymm0
    # left: B[i][j-1..j+6]
    leaq    -8(%r10), %r10
    vmovapd (%rdx, %r10), %ymm1
    # right: B[i][j+1..j+8]
    leaq    8(%r10), %r10
    vmovapd (%rdx, %r10), %ymm2
    # up: B[i-1][j..j+7]
    leaq    -%r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovapd (%r10, %rax), %ymm3
    # down: B[i+1][j..j+7]
    leaq    %r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovapd (%r10, %rax), %ymm4

    # Sum all five
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  .LC0(%rip), %ymm0, %ymm0

    # Store to A[i][j..j+7]
    movq    %r11, %r10
    salq    $3, %r10
    vmovapd %ymm0, (%rcx, %r10)

    # Advance j by 8
    addq    $8, %r11
    decq    %rax
    jnz     .Lpass2_vec

.Lpass2_scalar1:
    testq   %rcx, %rcx
    jz      .Lpass2_i_done

.Lpass2_scalar_loop:
    movq    %r11, %r10
    salq    $3, %r10        # r10 = r11 * 8

    # Load center
    vmovsd  (%rdx, %r10), %xmm0
    # Load left
    leaq    -8(%r10), %r10
    vmovsd  (%rdx, %r10), %xmm1
    # Load right
    leaq    8(%r10), %r10
    vmovsd  (%rdx, %r10), %xmm2
    # Load up
    leaq    -%r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovsd  (%r10, %rax), %xmm3
    # Load down
    leaq    %r15(%rdx), %r10
    movq    %r11, %rax
    salq    $3, %rax
    vmovsd  (%r10, %rax), %xmm4

    # Sum
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    # Multiply by 0.2
    vmulsd  .LC0(%rip), %xmm0, %xmm0

    # Store
    movq    %r11, %r10
    salq    $3, %r10
    vmovsd  %xmm0, (%rcx, %r10)

    addq    $1, %r11
    decq    %rcx
    jnz     .Lpass2_scalar_loop

.Lpass2_i_done:
    addq    $1, %rbp
    leaq    -2(%r13), %r10
    cmpq    %rbp, %r10
    jle     .Lpass2_i

    # Decrement tsteps and loop
    decq    %r8
    jnz     .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.LC0:
    .double 0.2
