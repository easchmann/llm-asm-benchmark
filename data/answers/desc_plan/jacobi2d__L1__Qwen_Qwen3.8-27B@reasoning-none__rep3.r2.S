# x86-64 Linux, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Constant 0.2
    .data
    .align 8
Lconst02:
    .double 0.2

    .text
jacobi2d:
    # Check n < 3 or tsteps < 1
    cmpq    $3, %rsi
    jl      .Lend
    cmpq    $1, %rdi
    jl      .Lend

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load constant 0.2 into ymm24
    vbroadcastsd %ymm24, %xmm24, Lconst02(%rip)

    # Setup:
    # r12 = stride = n * 8
    movq      %rsi, %r12
    salq      $3, %r12   # r12 = n * 8

    # r13 = n - 2 (interior width in elements)
    movq      %rsi, %r13
    subq      $2, %r13

    # r14 = A base
    # r15 = B base
    movq      %rdx, %r14
    movq      %rcx, %r15

    # Outer loop: tsteps times
.Louter_loop:
    # ---- Pass 1: B <- A ----
    # Iterate rows i from 1 to n-2
    # i is in %rbx (using rbx as row index)
    movq      $1, %rbx
.Lrow_loop_1:
    # Current row i = rbx
    # Compute base addresses for this row
    # rax = A[i] (row start)
    movq      %r14, %rax
    movq      %rbx, %rcx
    imulq     %r12, %rcx
    addq      %rax, %rcx       # rcx = A[i] start

    # rdx = A[i-1] = A[i] - stride
    movq      %rcx, %rdx
    subq      %r12, %rdx

    # r8 = A[i+1] = A[i] + stride
    movq      %rcx, %r8
    addq      %r12, %r8

    # r11 = B[i] start
    movq      %r15, %r11
    movq      %rbx, %r9
    imulq     %r12, %r9
    addq      %r11, %r9        # r9 = B[i] start, move to r11
    movq      %r9, %r11

    # Vector loop over interior columns
    # Pointers for vector loads start at column 1 (interior start)
    addq      $8, %rcx         # A[i] + 8
    addq      $8, %rdx         # A[i-1] + 8
    addq      $8, %r8          # A[i+1] + 8
    addq      $8, %r11         # B[i] + 8

    # r10 = count of full vectors
    movq      %r13, %rax
    shrq      $3, %rax
    movq      %rax, %r10

.Lvec_loop_1:
    # Load 8 doubles from each
    vmovupd   %ymm0, 0(%rcx)      # Center: A[i][c..c+7]
    vmovupd   %ymm1, 0(%rdx)      # Up: A[i-1][c..c+7]
    vmovupd   %ymm2, 0(%r8)       # Down: A[i+1][c..c+7]
    vmovupd   %ymm3, -8(%rcx)     # Left: A[i][c-1..c+6]
    vmovupd   %ymm4, 8(%rcx)      # Right: A[i][c+1..c+8]

    # Sum: ymm5 = ymm0 + ymm1 + ymm2 + ymm3 + ymm4
    vaddpd    %ymm1, %ymm0, %ymm5
    vaddpd    %ymm2, %ymm5, %ymm5
    vaddpd    %ymm3, %ymm5, %ymm5
    vaddpd    %ymm4, %ymm5, %ymm5

    # Multiply by 0.2
    vmulpd    %ymm24, %ymm5, %ymm5

    # Store to B
    vmovupd   0(%r11), %ymm5

    # Advance pointers by 64 bytes
    addq      $64, %rcx
    addq      $64, %rdx
    addq      $64, %r8
    addq      $64, %r11

    decq      %r10
    jnz       .Lvec_loop_1

    # Tail: scalar processing for remaining elements
    movq      %r13, %rax
    andq      $7, %rax
    movq      %rax, %r10

.Ltail_loop_1:
    # Scalar: B[i][c] = 0.2 * (A[i][c] + A[i][c-1] + A[i][c+1] + A[i+1][c] + A[i-1][c])
    vmovsd    %xmm0, 0(%rcx)       # A[i][c]
    vmovsd    %xmm1, -8(%rcx)      # A[i][c-1]
    vmovsd    %xmm2, 8(%rcx)       # A[i][c+1]
    vmovsd    %xmm3, 0(%r8)        # A[i+1][c]
    vmovsd    %xmm4, 0(%rdx)       # A[i-1][c]

    vaddsd    %xmm1, %xmm0, %xmm0
    vaddsd    %xmm2, %xmm0, %xmm0
    vaddsd    %xmm3, %xmm0, %xmm0
    vaddsd    %xmm4, %xmm0, %xmm0

    vmulsd    %xmm24, %xmm0, %xmm0

    vmovsd    0(%r11), %xmm0

    # Advance
    addq      $8, %rcx
    addq      $8, %rdx
    addq      $8, %r8
    addq      $8, %r11

    decq      %r10
    jnz       .Ltail_loop_1

    # Next row
    incq      %rbx
    cmpq      %rsi, %rbx
    jne       .Lrow_loop_1

    # ---- Pass 2: A <- B ----
    # Swap roles: read from B, write to A
    movq      $1, %rbx
.Lrow_loop_2:
    # Compute base addresses for this row
    # rcx = B[i]
    movq      %r15, %rax
    movq      %rbx, %rcx
    imulq     %r12, %rcx
    addq      %rax, %rcx       # rcx = B[i]

    # rdx = B[i-1]
    movq      %rcx, %rdx
    subq      %r12, %rdx

    # r8 = B[i+1]
    movq      %rcx, %r8
    addq      %r12, %r8

    # r11 = A[i] (output)
    movq      %r14, %rax
    movq      %rbx, %rcx
    imulq     %r12, %rcx
    addq      %rax, %rcx
    movq      %rcx, %r11

    # Setup vector pointers (interior start = +8)
    addq      $8, %rcx         # B[i] + 8
    addq      $8, %rdx         # B[i-1] + 8
    addq      $8, %r8          # B[i+1] + 8
    addq      $8, %r11         # A[i] + 8

    movq      %r13, %rax
    shrq      $3, %rax
    movq      %rax, %r10

.Lvec_loop_2:
    vmovupd   %ymm0, 0(%rcx)      # Center: B[i][c..c+7]
    vmovupd   %ymm1, 0(%rdx)      # Up: B[i-1][c..c+7]
    vmovupd   %ymm2, 0(%r8)       # Down: B[i+1][c..c+7]
    vmovupd   %ymm3, -8(%rcx)     # Left: B[i][c-1..c+6]
    vmovupd   %ymm4, 8(%rcx)      # Right: B[i][c+1..c+8]

    vaddpd    %ymm1, %ymm0, %ymm5
    vaddpd    %ymm2, %ymm5, %ymm5
    vaddpd    %ymm3, %ymm5, %ymm5
    vaddpd    %ymm4, %ymm5, %ymm5

    vmulpd    %ymm24, %ymm5, %ymm5

    vmovupd   0(%r11), %ymm5

    addq      $64, %rcx
    addq      $64, %rdx
    addq      $64, %r8
    addq      $64, %r11

    decq      %r10
    jnz       .Lvec_loop_2

    # Tail for pass 2
    movq      %r13, %rax
    andq      $7, %rax
    movq      %rax, %r10

.Ltail_loop_2:
    vmovsd    %xmm0, 0(%rcx)
    vmovsd    %xmm1, -8(%rcx)
    vmovsd    %xmm2, 8(%rcx)
    vmovsd    %xmm3, 0(%r8)
    vmovsd    %xmm4, 0(%rdx)

    vaddsd    %xmm1, %xmm0, %xmm0
    vaddsd    %xmm2, %xmm0, %xmm0
    vaddsd    %xmm3, %xmm0, %xmm0
    vaddsd    %xmm4, %xmm0, %xmm0

    vmulsd    %xmm24, %xmm0, %xmm0

    vmovsd    0(%r11), %xmm0

    addq      $8, %rcx
    addq      $8, %rdx
    addq      $8, %r8
    addq      $8, %r11

    decq      %r10
    jnz       .Ltail_loop_2

    incq      %rbx
    cmpq      %rsi, %rbx
    jne       .Lrow_loop_2

    # Decrement tsteps
    decq      %rdi
    jnz       .Louter_loop

.Lend:
    popq      %r15
    popq      %r14
    popq      %r13
    popq      %r12
    popq      %rbx
    vzeroupper
    ret
