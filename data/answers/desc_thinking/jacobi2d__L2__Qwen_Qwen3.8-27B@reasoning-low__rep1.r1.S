.globl jacobi2d
.type jacobi2d, @function
.text

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Save arguments to callee-saved registers
    movq  %rdi, %r15      # r15 = tsteps
    movq  %rsi, %r14      # r14 = n
    movq  %rdx, %r12      # r12 = A
    movq  %rcx, %r13      # r13 = B

    # Compute row stride in bytes
    movq  %r14, %rbp
    salq  $3, %rbp        # rbp = n * 8

    # Interior size
    leaq  -2(%r14), %rbx  # rbx = n - 2

    # Load 0.2 constant and broadcast to ymm0
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [0.2, 0.2, 0.2, 0.2]

    # ==================== Timestep loop ====================
.tstep_loop:

    # ---------- Step 1: B_interior = 0.2 * stencil(A) ----------
    movl    $1, %r8d          # i = 1

.row1_loop:
    # Compute row base addresses
    movq    %r8, %rax
    imulq   %rbp, %rax        # rax = i * (n*8)
    leaq    (%r12, %rax), %r11  # r11 = &A[i][0]
    movq    %r11, %r10
    subq    %rbp, %r10         # r10 = &A[i-1][0]
    movq    %r11, %rdx
    addq    %rbp, %rdx         # rdx = &A[i+1][0]
    leaq    (%r13, %rax), %rcx   # rcx = &B[i][0]

    # Vector loop (4 doubles at a time)
    movq    %rbx, %rax
    shrq    $2, %rax          # rax = (n-2) / 4
    movq    $8, %r9           # r9 = byte offset (starts at column 1)

.vec1_loop:
    vmovupd  (%r11, %r9),    %ymm2   # A[i][j..j+3]
    vmovupd  -8(%r11, %r9),  %ymm3   # A[i][j-1..j+2]
    vmovupd  8(%r11, %r9),   %ymm4   # A[i][j+1..j+4]
    vmovupd  (%rdx, %r9),    %ymm5   # A[i+1][j..j+3]
    vmovupd  (%r10, %r9),    %ymm1   # A[i-1][j..j+3]
    vaddpd   %ymm3, %ymm2, %ymm2
    vaddpd   %ymm4, %ymm2, %ymm2
    vaddpd   %ymm5, %ymm2, %ymm2
    vaddpd   %ymm1, %ymm2, %ymm2
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  %ymm2, (%rcx, %r9)
    addq     $32, %r9
    decq     %rax
    jnz      .vec1_loop

    # Scalar remainder
    movq    %rbx, %rax
    andq    $3, %rax          # rax = (n-2) % 4

.rem1_loop:
    movsd   (%r11, %r9), %xmm1
    addsd   -8(%r11, %r9), %xmm1
    addsd   8(%r11, %r9),  %xmm1
    addsd   (%rdx, %r9),   %xmm1
    addsd   (%r10, %r9),   %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx, %r9)
    addq    $8, %r9
    decq    %rax
    jnz     .rem1_loop

    # Next row
    incq    %r8
    cmpq    %rbx, %r8
    jle     .row1_loop

    # ---------- Step 2: A_interior = 0.2 * stencil(B) ----------
    movl    $1, %r8d          # i = 1

.row2_loop:
    movq    %r8, %rax
    imulq   %rbp, %rax        # rax = i * (n*8)
    leaq    (%r13, %rax), %r11  # r11 = &B[i][0]
    movq    %r11, %r10
    subq    %rbp, %r10         # r10 = &B[i-1][0]
    movq    %r11, %rdx
    addq    %rbp, %rdx         # rdx = &B[i+1][0]
    leaq    (%r12, %rax), %rcx   # rcx = &A[i][0]

    # Vector loop
    movq    %rbx, %rax
    shrq    $2, %rax
    movq    $8, %r9

.vec2_loop:
    vmovupd  (%r11, %r9),    %ymm2   # B[i][j..j+3]
    vmovupd  -8(%r11, %r9),  %ymm3   # B[i][j-1..j+2]
    vmovupd  8(%r11, %r9),   %ymm4   # B[i][j+1..j+4]
    vmovupd  (%rdx, %r9),    %ymm5   # B[i+1][j..j+3]
    vmovupd  (%r10, %r9),    %ymm1   # B[i-1][j..j+3]
    vaddpd   %ymm3, %ymm2, %ymm2
    vaddpd   %ymm4, %ymm2, %ymm2
    vaddpd   %ymm5, %ymm2, %ymm2
    vaddpd   %ymm1, %ymm2, %ymm2
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  %ymm2, (%rcx, %r9)
    addq     $32, %r9
    decq     %rax
    jnz      .vec2_loop

    # Scalar remainder
    movq    %rbx, %rax
    andq    $3, %rax

.rem2_loop:
    movsd   (%r11, %r9), %xmm1
    addsd   -8(%r11, %r9), %xmm1
    addsd   8(%r11, %r9),  %xmm1
    addsd   (%rdx, %r9),   %xmm1
    addsd   (%r10, %r9),   %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx, %r9)
    addq    $8, %r9
    decq    %rax
    jnz     .rem2_loop

    # Next row
    incq    %r8
    cmpq    %rbx, %r8
    jle     .row2_loop

    # Decrement timestep counter
    decq    %r15
    jnz     .tstep_loop

    # ==================== Epilogue ====================
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
