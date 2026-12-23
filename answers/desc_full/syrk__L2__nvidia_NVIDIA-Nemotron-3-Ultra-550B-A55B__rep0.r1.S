.section .text
.globl syrk
.type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C = alpha * A * A^T + beta * C  (lower triangle only, row-major)
syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack space for alpha (8 bytes) and beta (8 bytes)
    subq    $16, %rsp
    vmovsd  %xmm2, (%rsp)        # alpha (was in xmm2 per calling convention)
    vmovsd  %xmm3, 8(%rsp)       # beta (was in xmm3)

    # Arguments per System V AMD64 ABI:
    # %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A
    movq    %rdi, %rbx           # n
    movq    %rsi, %rbp           # m
    movq    %rdx, %r12           # C
    movq    %rcx, %r13           # A

    # alpha/beta already saved to stack from xmm2/xmm3 (shadow space)
    # Actually, calling convention: xmm0=alpha, xmm1=beta, xmm2, xmm3 are free
    # But the function signature says alpha in xmm0, beta in xmm1
    # Let me fix: alpha in xmm0, beta in xmm1
    vmovsd  %xmm0, (%rsp)        # alpha
    vmovsd  %xmm1, 8(%rsp)       # beta

    xorq    %r14, %r14           # i = 0
.loop_i:
    cmpq    %r14, %rbx
    jge     .end_i

    # row_i_ptr = A + i * m
    movq    %r14, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax
    movq    %rax, %r8            # %r8 = row_i_ptr

    xorq    %r15, %r15           # j = 0
.loop_j:
    cmpq    %r15, %r14
    jl      .end_j               # only lower triangle (j <= i)

    # row_j_ptr = A + j * m
    movq    %r15, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax
    movq    %rax, %r9            # %r9 = row_j_ptr

    # Initialize accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator in ymm0

    # Vectorized loop over k (4 doubles per iteration)
    xorq    %rax, %rax            # k = 0
    movq    %rbp, %rcx
    shrq    $2, %rcx              # m / 4
    testq   %rcx, %rcx
    jz      .remainder_k

.loop_k4:
    vmovupd (%r8,%rax,8), %ymm1       # load row_i chunk
    vmovupd (%r9,%rax,8), %ymm2       # load row_j chunk
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    decq    %rcx
    jnz     .loop_k4

.remainder_k:
    movq    %rbp, %rcx
    andq    $3, %rcx               # m % 4
    testq   %rcx, %rcx
    jz      .reduce_sum

.loop_k1:
    vmovsd  (%r8,%rax,8), %xmm1
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    decq    %rcx
    jnz     .loop_k1

.reduce_sum:
    # Horizontal sum of ymm0 (4 doubles) -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1      # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0        # add upper to lower (now 2 doubles in xmm0)
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal add: [a,b] -> [a+b, a+b]
    # xmm0[63:0] now contains the sum

    # Multiply by alpha
    vmulsd  (%rsp), %xmm0, %xmm0       # * alpha

    # Load C[i*n + j], multiply by beta, add
    movq    %r14, %rax
    imulq   %rbx, %rax                 # i * n
    addq    %r15, %rax                 # + j
    vmovsd  (%r12,%rax,8), %xmm1       # C[i,j]
    vmulsd  8(%rsp), %xmm1, %xmm1      # * beta
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)       # store back

    incq    %r15
    jmp     .loop_j

.end_j:
    incq    %r14
    jmp     .loop_i

.end_i:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
