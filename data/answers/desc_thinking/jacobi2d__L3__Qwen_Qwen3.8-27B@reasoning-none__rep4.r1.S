.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r12    # tsteps
    movq    %rsi, %r13    # n
    movq    %rdx, %r14    # A
    movq    %rcx, %r15    # B

    # r8 will hold n for repeated use
    movq    %r13, %r8

    # Pre-compute 0.2 in xmm0
    xorpd   %xmm0, %xmm0
    movsd   .LC0, %xmm0   # 0.2

    # outer loop: tsteps times
.L2:
    # === Step 1: B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1]) for i,j in 1..n-2 ===
    movq    $1, %r10      # r10 = i (row index)

.L4:
    # i = r10, must be < n-1
    leaq    -2(%r8), %rax
    cmpq    %rax, %r10
    jge     .L5           # if i >= n-1, stop

    # j loop
    movq    $1, %r11      # r11 = j

.L6:
    cmpq    %rax, %r11
    jge     .L7           # if j >= n-1, stop

    # Compute B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    # rcx = &A[i][0], rdx = &B[i][0]
    movq    %r10, %rax
    imulq   %r8, %rax     # rax = i * n
    leaq    (%r14, %rax, 1), %rcx   # rcx = &A[i][0]
    leaq    (%r15, %rax, 1), %rdx   # rdx = &B[i][0]

    # Load A[i][j]
    movsd   (%rcx, %r11, 8), %xmm1   # xmm1 = A[i][j]

    # Add A[i][j-1]
    leaq    -8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i][j+1]
    leaq    8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i-1][j]: address = rcx + 8*(j - n)
    movq    %r11, %rax
    subq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add A[i+1][j]: address = rcx + 8*(j + n)
    movq    %r11, %rax
    addq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[i][j]
    movsd   %xmm1, (%rdx, %r11, 8)

    addq    $1, %r11
    jmp     .L6

.L7:
    addq    $1, %r10
    jmp     .L4

.L5:
    # === Step 2: A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1]) for i,j in 1..n-2 ===
    movq    $1, %r10      # r10 = i

.L8:
    leaq    -2(%r8), %rax
    cmpq    %rax, %r10
    jge     .L9           # if i >= n-1, stop

    movq    $1, %r11      # r11 = j

.L10:
    cmpq    %rax, %r11
    jge     .L11          # if j >= n-1, stop

    # rcx = &B[i][0], rdx = &A[i][0]
    movq    %r10, %rax
    imulq   %r8, %rax     # rax = i * n
    leaq    (%r15, %rax, 1), %rcx   # rcx = &B[i][0]
    leaq    (%r14, %rax, 1), %rdx   # rdx = &A[i][0]

    # Load B[i][j]
    movsd   (%rcx, %r11, 8), %xmm1

    # Add B[i][j-1]
    leaq    -8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i][j+1]
    leaq    8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i-1][j]: address = rcx + 8*(j - n)
    movq    %r11, %rax
    subq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i+1][j]: address = rcx + 8*(j + n)
    movq    %r11, %rax
    addq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to A[i][j]
    movsd   %xmm1, (%rdx, %r11, 8)

    addq    $1, %r11
    jmp     .L10

.L11:
    addq    $1, %r10
    jmp     .L8

.L9:
    # Decrement tsteps
    decq    %r12
    cmpq    $0, %r12
    jg      .L2

    # epilogue
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.LC0:
    .long   0
    .long   1065353216   # 0.2 as double: 0x3FCA000000000000

.size jacobi2d, .-jacobi2d
