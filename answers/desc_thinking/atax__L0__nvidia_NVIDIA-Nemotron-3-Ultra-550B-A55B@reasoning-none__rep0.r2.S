.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
# System V AMD64 ABI: RBP, RBX, R12-R15 are callee-saved.
# We use AVX2 (YMM registers, 256-bit = 4 doubles).

.align 16
atax:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack alignment: entry RSP = 8 (mod 16). 6 pushes = 48 bytes. 8+48=56 (8 mod 16).
    # Subtract 8 to align to 16 bytes for AVX stack operations (not strictly used here but safe).
    subq    $8, %rsp

    # Register assignment:
    # r12 = m, r13 = n, r14 = A, r15 = x, r8 = y, r9 = tmp
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    # r8 (y), r9 (tmp) already in place

    # 1. Initialize y[0..n-1] = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0.0 (4 doubles)
    movq    %r8, %rdi                    # rdi = y (destination)
    movq    %r13, %rcx                   # rcx = n
    shrq    $2, %rcx                     # rcx = n / 4 (vector count)
    testq   %rcx, %rcx
    jz      .L_y_scalar_init
.L_y_vec_init:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_y_vec_init
.L_y_scalar_init:
    # Handle remainder n % 4
    movq    %r13, %rcx
    andq    $3, %rcx                     # rcx = n % 4
    testq   %rcx, %rcx
    jz      .L_y_init_done
    movq    %r8, %rdi
    movq    %r13, %rax
    subq    %rcx, %rax                   # rax = n - rem
    leaq    (%rdi,%rax,8), %rdi          # rdi = &y[n-rem]
.L_y_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_y_scalar_loop
.L_y_init_done:

    # 2. Outer loop over i (0 to m-1)
    # Use rbx as loop counter i
    xorq    %rbx, %rbx                   # rbx = i = 0
    testq   %r12, %r12
    jle     .L_outer_done                # m >= 1 per spec, but safety check

.L_outer_loop:
    # tmp[i] = 0.0; compute dot product A[i,:] * x[:]
    vxorpd  %ymm1, %ymm1, %ymm1          # ymm1 = vector accumulator (4 partial sums)

    # Pointer to row i: A + i * n
    movq    %rbx, %rax
    imulq   %r13, %rax                   # rax = i * n
    leaq    (%r14,%rax,8), %rdi          # rdi = &A[i*n]
    movq    %r15, %rsi                   # rsi = x

    # Vectorized dot product (4 doubles per iteration)
    movq    %r13, %rcx
    shrq    $2, %rcx                     # rcx = n / 4
    testq   %rcx, %rcx
    jz      .L_dot_scalar
.L_dot_vec:
    vmovupd (%rdi), %ymm2                # load 4 A elements
    vmovupd (%rsi), %ymm3                # load 4 x elements
    vmulpd  %ymm3, %ymm2, %ymm2          # A * x
    vaddpd  %ymm2, %ymm1, %ymm1          # accumulate
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_dot_vec

.L_dot_scalar:
    # Remainder n % 4
    movq    %r13, %rcx
    andq    $3, %rcx                     # rcx = n % 4
    testq   %rcx, %rcx
    jz      .L_dot_hsum
    movq    %r13, %rdx
    subq    %rcx, %rdx                   # rdx = n - rem
    leaq    (%rdi,%rdx,8), %rdi
    leaq    (%rsi,%rdx,8), %rsi
.L_dot_scalar_loop:
    vmovsd  (%rdi), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1          # add to low lane of ymm1
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_dot_scalar_loop

.L_dot_hsum:
    # Horizontal sum of ymm1 -> scalar in xmm1
    # ymm1 = [a3, a2, a1, a0]
    vextractf128 $1, %ymm1, %xmm2        # xmm2 = [a3, a2]
    vaddpd  %xmm2, %xmm1, %xmm1          # xmm1 = [a1+a3, a0+a2]
    vhaddpd %xmm1, %xmm1, %xmm1          # xmm1 = [sum, sum]
    # Store tmp[i] = sum
    vmovsd  %xmm1, (%r9,%rbx,8)

    # 3. Update y[:] += A[i,:] * tmp[i]
    # Broadcast tmp[i] to ymm2
    vbroadcastsd (%r9,%rbx,8), %ymm2     # ymm2 = [tmp_i, tmp_i, tmp_i, tmp_i]

    # Reset pointers for row i
    leaq    (%r14,%rax,8), %rdi          # rdi = &A[i*n] (rax still holds i*n)
    movq    %r8, %rsi                    # rsi = y

    movq    %r13, %rcx
    shrq    $2, %rcx                     # rcx = n / 4
    testq   %rcx, %rcx
    jz      .L_y_update_scalar
.L_y_update_vec:
    vmovupd (%rdi), %ymm3                # load 4 A elements
    vmulpd  %ymm2, %ymm3, %ymm3          # A * tmp_i
    vaddpd  (%rsi), %ymm3, %ymm3         # y + A*tmp_i  (FIXED: memory source first)
    vmovupd %ymm3, (%rsi)                # store back to y
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_y_update_vec

.L_y_update_scalar:
    # Remainder n % 4
    movq    %r13, %rcx
    andq    $3, %rcx                     # rcx = n % 4
    testq   %rcx, %rcx
    jz      .L_outer_next
    movq    %r13, %rdx
    subq    %rcx, %rdx                   # rdx = n - rem
    leaq    (%rdi,%rdx,8), %rdi
    leaq    (%rsi,%rdx,8), %rsi
.L_y_update_scalar_loop:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3          # A * tmp_i (xmm2 low lane = tmp_i)
    vaddsd  (%rsi), %xmm3, %xmm3         # y + ...
    vmovsd  %xmm3, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_y_update_scalar_loop

.L_outer_next:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_outer_loop

.L_outer_done:
    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

