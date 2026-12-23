    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save inputs into callee-saved registers
    movq    %rsi, %rbp              # rbp = n
    movq    %rbp, %rax
    shlq    $3, %rax                # rax = n * 8 (row stride in bytes)
    leaq    -2(%rbp), %rbx          # rbx = n - 2 (interior count)

    # Preload 0.2 into ymm0 (all 8 lanes)
    # 0.2 = 0x3FC999999999999A in IEEE 754 double
    movabs  $0x3FC999999999999A, %r11
    movq    %r11, %xmm0
    vshufpd $0x11, %ymm0, %ymm0, %ymm0       # broadcast lower 64 bits to all 128-bit lanes
    vinsertf128 $1, %xmm0, %ymm0, %ymm0     # copy to upper 128 bits

tsteps_loop:
    # ========== Phase 1: B[i][j] = 0.2 * (A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j]) ==========
    leaq    (%rdx, %rax, 1), %r14   # r14 = A[1][0]
    leaq    (%rcx, %rax, 1), %r15   # r15 = B[1][0]
    movq    %rbx, %r11              # r11 = row countdown (n-2)

row1:
    # Compute up/down row pointers
    movq    %r14, %r8
    subq    %rax, %r8               # r8 = A[i-1][0]
    leaq    (%r14, %rax, 1), %r9    # r9 = A[i+1][0]

    # Compute nvec = (n-2)/8 and ntail = (n-2)%8
    movq    %rbx, %r12
    shrq    $3, %r12
    movq    %rbx, %r13
    andq    $7, %r13

    # Vectorized column loop (8 doubles at a time)
    movq    $8, %r10                # r10 = byte offset (column 1)
    testq   %r12, %r12
    jz      tail1

col1:
    vmovupd (%r8, %r10, 1), %ymm1       # A[i-1][col..col+7]
    vmovupd -8(%r14, %r10, 1), %ymm2    # A[i][col-1..col+6]
    vmovupd (%r14, %r10, 1), %ymm3      # A[i][col..col+7]
    vmovupd 8(%r14, %r10, 1), %ymm4     # A[i][col+1..col+8]
    vmovupd (%r9, %r10, 1), %ymm5       # A[i+1][col..col+7]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15, %r10, 1)

    addq    $64, %r10
    decq    %r12
    jnz     col1

    # Scalar tail
tail1:
    testq   %r13, %r13
    jz      nextrow1

tail1_loop:
    movsd   (%r8, %r10, 1), %xmm1
    movsd   -8(%r14, %r10, 1), %xmm2
    movsd   (%r14, %r10, 1), %xmm3
    movsd   8(%r14, %r10, 1), %xmm4
    movsd   (%r9, %r10, 1), %xmm5
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15, %r10, 1)
    addq    $8, %r10
    decq    %r13
    jnz     tail1_loop

nextrow1:
    addq    %rax, %r14
    addq    %rax, %r15
    decq    %r11
    jnz     row1

    # ========== Phase 2: A[i][j] = 0.2 * (B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j]) ==========
    leaq    (%rcx, %rax, 1), %r14   # r14 = B[1][0] (source)
    leaq    (%rdx, %rax, 1), %r15   # r15 = A[1][0] (destination)
    movq    %rbx, %r11              # row countdown

row2:
    movq    %r14, %r8
    subq    %rax, %r8               # r8 = B[i-1][0]
    leaq    (%r14, %rax, 1), %r9    # r9 = B[i+1][0]

    movq    %rbx, %r12
    shrq    $3, %r12
    movq    %rbx, %r13
    andq    $7, %r13

    movq    $8, %r10
    testq   %r12, %r12
    jz      tail2

col2:
    vmovupd (%r8, %r10, 1), %ymm1
    vmovupd -8(%r14, %r10, 1), %ymm2
    vmovupd (%r14, %r10, 1), %ymm3
    vmovupd 8(%r14, %r10, 1), %ymm4
    vmovupd (%r9, %r10, 1), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15, %r10, 1)

    addq    $64, %r10
    decq    %r12
    jnz     col2

tail2:
    testq   %r13, %r13
    jz      nextrow2

tail2_loop:
    movsd   (%r8, %r10, 1), %xmm1
    movsd   -8(%r14, %r10, 1), %xmm2
    movsd   (%r14, %r10, 1), %xmm3
    movsd   8(%r14, %r10, 1), %xmm4
    movsd   (%r9, %r10, 1), %xmm5
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15, %r10, 1)
    addq    $8, %r10
    decq    %r13
    jnz     tail2_loop

nextrow2:
    addq    %rax, %r14
    addq    %rax, %r15
    decq    %r11
    jnz     row2

    decq    %rdi
    jnz     tsteps_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
