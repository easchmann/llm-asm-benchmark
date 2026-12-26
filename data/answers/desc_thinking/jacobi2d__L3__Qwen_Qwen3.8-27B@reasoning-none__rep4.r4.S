.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12    # r12 = tsteps
    movq    %rsi, %r13    # r13 = n
    movq    %rdx, %r14    # r14 = A
    movq    %rcx, %r15    # r15 = B

    # Pre-compute 0.2 in xmm0
    # 0.2 as double is 0x3FCA000000000000
    movq    $0x3FCA000000000000, %r11
    movq    %r11, %xmm0

.Louter:
    # Pre-compute n-1 in r9 for loop bounds
    leaq    -1(%r13), %r9  # r9 = n - 1

    # === Step 1: B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1]) ===
    movq    $1, %r10      # r10 = i (row index)

.Lrow_loop1:
    cmpq    %r9, %r10
    jge     .Lstep2_start # if i >= n-1, stop

    # j loop
    movq    $1, %r11      # r11 = j

.Lcol_loop1:
    cmpq    %r9, %r11
    jge     .Lnext_row1   # if j >= n-1, stop

    # Compute B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    # r14 = A, r15 = B, r13 = n, r10 = i, r11 = j
    # Row offset: i * n * 8 bytes
    movq    %r10, %rax
    imulq   %r13, %rax     # rax = i * n
    leaq    (%r14, %rax, 8), %rbx  # rbx = &A[i][0]
    leaq    (%r15, %rax, 8), %rcx  # rcx = &B[i][0]

    # Load A[i][j]
    movsd   0(%rbx, %r11, 8), %xmm1   # xmm1 = A[i][j]

    # Add A[i][j-1]
    movsd   -8(%rbx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i][j+1]
    movsd   8(%rbx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i-1][j]: row i-1, same col j
    movq    %r11, %rax
    subq    %r13, %rax     # rax = j - n
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i+1][j]: row i+1, same col j
    movq    %r11, %rax
    addq    %r13, %rax     # rax = j + n
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[i][j]
    movsd   %xmm1, 0(%rcx, %r11, 8)

    addq    $1, %r11
    jmp     .Lcol_loop1

.Lnext_row1:
    addq    $1, %r10
    jmp     .Lrow_loop1

.Lstep2_start:
    # === Step 2: A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1]) ===
    movq    $1, %r10      # r10 = i

.Lrow_loop2:
    cmpq    %r9, %r10
    jge     .Lend_step    # if i >= n-1, stop

    movq    $1, %r11      # r11 = j

.Lcol_loop2:
    cmpq    %r9, %r11
    jge     .Lnext_row2   # if j >= n-1, stop

    # r14 = A, r15 = B, r13 = n, r10 = i, r11 = j
    # Row offset: i * n * 8 bytes
    movq    %r10, %rax
    imulq   %r13, %rax     # rax = i * n
    leaq    (%r15, %rax, 8), %rbx  # rbx = &B[i][0]
    leaq    (%r14, %rax, 8), %rcx  # rcx = &A[i][0]

    # Load B[i][j]
    movsd   0(%rbx, %r11, 8), %xmm1

    # Add B[i][j-1]
    movsd   -8(%rbx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i][j+1]
    movsd   8(%rbx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i-1][j]: row i-1, same col j
    movq    %r11, %rax
    subq    %r13, %rax     # rax = j - n
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i+1][j]: row i+1, same col j
    movq    %r11, %rax
    addq    %r13, %rax     # rax = j + n
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to A[i][j]
    movsd   %xmm1, 0(%rcx, %r11, 8)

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

    # Restore callee-saved registers
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d
