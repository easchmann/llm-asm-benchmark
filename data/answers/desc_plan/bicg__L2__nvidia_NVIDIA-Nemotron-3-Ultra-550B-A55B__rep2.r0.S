.text
.globl bicg
.type bicg, @function
bicg:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into preserved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    56(%rsp), %r10      # r (7th argument, after 6 pushes)
    # q is in %r8, p is in %r9 (caller-saved, keep them)

    # Compute row stride in bytes: stride = m * 8
    movq    %r12, %r11
    shlq    $3, %r11

    # ------------------------------------------------------------
    # Compute s = A^T * r   (s has length m)
    # ------------------------------------------------------------
    # Vectorised part: process 4 columns at a time (j_byte = 0, 32, ...)
    movq    %r12, %rax
    andq    $-4, %rax           # m_vec = m & ~3 (number of elements)
    shlq    $3, %rax            # m_vec_bytes = m_vec * 8
    xorq    %rbx, %rbx          # j_byte = 0
    cmpq    %rax, %rbx
    jge     .Ls_remainder       # skip if m_vec_bytes == 0

.Ls_vec_outer:
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 accumulators
    leaq    (%r14,%rbx), %rbp       # row_ptr = A + j_byte
    xorq    %rcx, %rcx              # i = 0

.Ls_vec_inner:
    vmovupd (%rbp), %ymm1                   # load A[i, j..j+3]
    vbroadcastsd (%r10,%rcx,8), %ymm2       # broadcast r[i]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %r11, %rbp                      # row_ptr += stride
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ls_vec_inner

    vmovupd %ymm0, (%r15,%rbx)              # store 4 results to s
    addq    $32, %rbx                       # j_byte += 32
    cmpq    %rax, %rbx
    jl      .Ls_vec_outer

# Remainder part for s (1..3 columns)
.Ls_remainder:
    movq    %r12, %rax
    shlq    $3, %rax            # m_bytes = m * 8
    cmpq    %rax, %rbx
    jge     .Lq_start           # done with s

    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator
    leaq    (%r14,%rbx), %rbp       # row_ptr = A + j_byte
    xorq    %rcx, %rcx              # i = 0

.Ls_rem_inner:
    vmovsd  (%rbp), %xmm1
    vmulsd  (%r10,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r11, %rbp
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ls_rem_inner

    vmovsd  %xmm0, (%r15,%rbx)      # store to s
    addq    $8, %rbx                # j_byte += 8
    jmp     .Ls_remainder

# ------------------------------------------------------------
# Compute q = A * p   (q has length n)
# ------------------------------------------------------------
.Lq_start:
    movq    %r14, %rbp          # row_ptr = A (start of first row)
    xorq    %rbx, %rbx          # i = 0
    testq   %r13, %r13
    jz      .Lepilogue          # n == 0 (should not happen per spec)

.Lq_outer:
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 partial sums
    xorq    %rcx, %rcx              # j_byte = 0
    movq    %r12, %rax
    andq    $-4, %rax
    shlq    $3, %rax                # m_vec_bytes
    testq   %rax, %rax
    jz      .Lq_hsum                # skip vector loop if m_vec == 0

.Lq_vec_inner:
    vmovupd (%rbp,%rcx), %ymm1      # load 4 from A row
    vmovupd (%r9,%rcx), %ymm2       # load 4 from p
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    cmpq    %rax, %rcx
    jl      .Lq_vec_inner

# Horizontal sum of the 4 partial sums in ymm0 -> xmm0[0]
.Lq_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

# Remainder part for q (1..3 elements)
    movq    %r12, %rax
    shlq    $3, %rax                # m_bytes
    cmpq    %rax, %rcx
    jge     .Lq_store

.Lq_rem_inner:
    vmovsd  (%rbp,%rcx), %xmm1
    vmulsd  (%r9,%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rcx
    cmpq    %rax, %rcx
    jl      .Lq_rem_inner

.Lq_store:
    vmovsd  %xmm0, (%r8,%rbx,8)     # q[i] = sum
    addq    %r11, %rbp              # row_ptr += stride
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lq_outer

# ------------------------------------------------------------
# Epilogue
# ------------------------------------------------------------
.Lepilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.size bicg, .-bicg
