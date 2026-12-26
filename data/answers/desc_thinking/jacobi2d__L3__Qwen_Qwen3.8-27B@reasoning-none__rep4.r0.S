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
    subq    $0, %rsp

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
    movq    %r13, %r10    # r10 = i (row index)
    addq    $1, %r10      # start at i=1

.L4:
    # i = r10, must be < n-1
    leaq    -2(%r8), %rax
    cmpq    %rax, %r10
    jae     .L5           # if i >= n-1, stop

    # j loop
    movq    $1, %r11      # r11 = j

.L6:
    cmpq    %rax, %r11
    jae     .L7           # if j >= n-1, stop

    # Compute B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    # Index of A[i][j] = i*n + j
    # We'll compute the base offset for row i of A: i*n
    # Then A[i][j] = A + i*n + j
    # A[i-1][j] = A + (i-1)*n + j
    # A[i+1][j] = A + (i+1)*n + j
    # A[i][j-1] = A + i*n + (j-1)
    # A[i][j+1] = A + i*n + (j+1)

    # Compute i*n
    movq    %r10, %rax
    imulq   %r8, %rax     # rax = i * n
    # A base for row i: r14 + rax
    leaq    (%r14, %rax, 1), %rcx   # rcx = &A[i][0]

    # B base for row i: r15 + rax
    leaq    (%r15, %rax, 1), %rdx   # rdx = &B[i][0]

    # Now:
    # A[i][j]   = *(rcx + j)
    # A[i][j-1] = *(rcx + j - 1)
    # A[i][j+1] = *(rcx + j + 1)
    # A[i-1][j] = *(rcx - n + j)  = *(r14 + (i-1)*n + j)
    # A[i+1][j] = *(rcx + n + j)  = *(r14 + (i+1)*n + j)

    # Load A[i][j]
    movsd   (%rcx, %r11, 8), %xmm1   # xmm1 = A[i][j]

    # Load A[i][j-1]
    leaq    -8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm1, %xmm2              # xmm2 = A[i][j] + A[i][j-1]

    # Load A[i][j+1]
    leaq    8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm3
    addsd   %xmm2, %xmm3              # xmm3 = A[i][j] + A[i][j-1] + A[i][j+1]

    # Load A[i-1][j]
    leaq    -8(%rcx, %r8, 8, %r11, 8), %rax
    # Actually, (i-1)*n + j = i*n - n + j
    # rcx = A + i*n, so A + i*n - n + j = rcx - n + j
    # n is r8, j is r11
    leaq    (%rcx, %r11, 8), %rax
    leaq    -(%r8, 1, 8), %rbx        # rbx = -n in bytes? No, r8 is in elements.
    # Let me redo this more carefully.
    # A[i-1][j] address = r14 + (i-1)*n*8 + j*8 = r14 + i*n*8 - n*8 + j*8
    # rcx = r14 + i*n*8
    # So A[i-1][j] = rcx - n*8 + j*8
    # Let's compute this as: leaq with rcx, scaled r11, and offset -n*8
    # But we can't have two scaled registers easily. Let's use separate loads.

    # Let me restart the computation more cleanly.
    # I'll compute each term separately and add them up.

    # Let's use a different approach: compute the sum step by step.
    # sum = A[i][j]
    # sum += A[i-1][j]
    # sum += A[i+1][j]
    # sum += A[i][j-1]
    # sum += A[i][j+1]
    # B[i][j] = 0.2 * sum

    # rcx = &A[i][0]
    # Address of A[i][j]   = rcx + j*8
    # Address of A[i][j-1] = rcx + (j-1)*8
    # Address of A[i][j+1] = rcx + (j+1)*8
    # Address of A[i-1][j] = rcx - n*8 + j*8
    # Address of A[i+1][j] = rcx + n*8 + j*8

    # Load A[i][j] into xmm1
    movsd   (%rcx, %r11, 8), %xmm1

    # Add A[i-1][j]: address = rcx + j*8 - n*8
    # Compute offset: j*8 - n*8 = (j - n)*8
    leaq    -8(%rcx, %r11, 8), %rax   # this is wrong, let me think again
    # rcx + r11*8 - r8*8
    # I'll compute it as: movq r11, rax; imul rax, 8; sub r8*8... too complex
    # Better: use leaq with multiple scale factors? AT&T leaq supports one scale factor.
    # Let's just compute the address in a register.
    # addr = rcx + r11*8 - r8*8
    # = rcx + 8*(r11 - r8)
    movq    %r11, %rax
    subq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1              # xmm1 += A[i-1][j]

    # Add A[i+1][j]: address = rcx + r11*8 + r8*8 = rcx + 8*(r11 + r8)
    movq    %r11, %rax
    addq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1              # xmm1 += A[i+1][j]

    # Add A[i][j-1]: address = rcx + (r11-1)*8
    leaq    -8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1              # xmm1 += A[i][j-1]

    # Add A[i][j+1]: address = rcx + (r11+1)*8
    leaq    8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1              # xmm1 += A[i][j+1]

    # Now xmm1 = sum of all 5 terms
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
    movq    %r13, %r10    # r10 = i
    addq    $1, %r10      # start at i=1

.L8:
    leaq    -2(%r8), %rax
    cmpq    %rax, %r10
    jae     .L9           # if i >= n-1, stop

    movq    $1, %r11      # r11 = j

.L10:
    cmpq    %rax, %r11
    jae     .L11          # if j >= n-1, stop

    # rcx = &B[i][0]
    # rdx = &A[i][0]
    movq    %r10, %rax
    imulq   %r8, %rax     # rax = i * n
    leaq    (%r15, %rax, 1), %rcx   # rcx = &B[i][0]
    leaq    (%r14, %rax, 1), %rdx   # rdx = &A[i][0]

    # Load B[i][j]
    movsd   (%rcx, %r11, 8), %xmm1

    # Add B[i-1][j]: address = rcx + 8*(r11 - r8)
    movq    %r11, %rax
    subq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i+1][j]: address = rcx + 8*(r11 + r8)
    movq    %r11, %rax
    addq    %r8, %rax
    leaq    (%rcx, %rax, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i][j-1]
    leaq    -8(%rcx, %r11, 8), %rax
    movsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # Add B[i][j+1]
    leaq    8(%rcx, %r11, 8), %rax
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
    addq    $0, %rsp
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
