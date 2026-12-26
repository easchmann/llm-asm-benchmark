.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r12    # tsteps
    movq    %rsi, %r13    # n
    movq    %rdx, %r14    # A
    movq    %rcx, %r15    # B

    # Pre-compute 0.2 in xmm0
    xorpd   %xmm0, %xmm0
    movsd   .LC0, %xmm0   # 0.2

    # nminus1 = n - 1, we iterate i from 1 to n-2
    # i.e., i < n-1
.Louter:
    # === Step 1: B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1]) for i,j in 1..n-2 ===
    movq    $1, %r10      # r10 = i (row index)

.Lrow_loop1:
    leaq    -1(%r13), %rax
    cmpq    %rax, %r10
    jge     .Lstep2_start # if i >= n-1, stop

    # j loop
    movq    $1, %r11      # r11 = j

.Lcol_loop1:
    cmpq    %rax, %r11
    jge     .Lnext_row1   # if j >= n-1, stop

    # Compute B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    # rcx = &A[i][0], rdx = &B[i][0]
    movq    %r10, %rax
    imulq   %r13, %rax     # rax = i * n
    leaq    (%r14, %rax, 1), %rcx   # rcx = &A[i][0]
    leaq    (%r15, %rax, 1), %rdx   # rdx = &B[i][0]

    # Load A[i][j]
    movsd   8(%rcx, %r11, 8), %xmm1   # xmm1 = A[i][j]

    # Add A[i][j-1]
    movsd   -8(%rcx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i][j+1]
    movsd   16(%rcx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i-1][j]: address = rcx + 8*(j - n)
    movq    %r11, %rax
    subq    %r13, %rax
    leaq    8(%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i+1][j]: address = rcx + 8*(j + n)
    movq    %r11, %rax
    addq    %r13, %rax
    leaq    8(%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[i][j]
    movsd   8(%rdx, %r11, 8), %xmm1

    addq    $1, %r11
    jmp     .Lcol_loop1

.Lnext_row1:
    addq    $1, %r10
    jmp     .Lrow_loop1

.Lstep2_start:
    # === Step 2: A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1]) for i,j in 1..n-2 ===
    movq    $1, %r10      # r10 = i

.Lrow_loop2:
    leaq    -1(%r13), %rax
    cmpq    %rax, %r10
    jge     .Lend_step    # if i >= n-1, stop

    movq    $1, %r11      # r11 = j

.Lcol_loop2:
    cmpq    %rax, %r11
    jge     .Lnext_row2   # if j >= n-1, stop

    # rcx = &B[i][0], rdx = &A[i][0]
    movq    %r10, %rax
    imulq   %r13, %rax     # rax = i * n
    leaq    (%r15, %rax, 1), %rcx   # rcx = &B[i][0]
    leaq    (%r14, %rax, 1), %rdx   # rdx = &A[i][0]

    # Load B[i][j]
    movsd   8(%rcx, %r11, 8), %xmm1

    # Add B[i][j-1]
    movsd   -8(%rcx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i][j+1]
    movsd   16(%rcx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i-1][j]: address = rcx + 8*(j - n)
    movq    %r11, %rax
    subq    %r13, %rax
    leaq    8(%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i+1][j]: address = rcx + 8*(j + n)
    movq    %r11, %rax
    addq    %r13, %rax
    leaq    8(%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to A[i][j]
    movsd   8(%rdx, %r11, 8), %xmm1

    addq    $1, %r11
    jmp     .Lcol_loop2

.Lnext_row2:
    addq    $1, %r10
    jmp     .Lrow_loop2

.Lend_step:
    # Decrement tsteps
    decq    %r12
    cmpq    $0, %r12
    jg      .Louter

    ret

.LC0:
    .long   0
    .long   1065353216   # 0.2 as double: 0x3FCA000000000000

.size jacobi2d, .-jacobi2d
