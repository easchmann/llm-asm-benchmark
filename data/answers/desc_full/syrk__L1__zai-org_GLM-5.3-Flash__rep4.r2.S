# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for every 0 <= j <= i < n:
#     C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# C is n x n, A is n x m, both row-major. Only the lower triangle of C
# (including the diagonal) is touched; entries above the diagonal are
# left unchanged.
#
# Strategy: for each row i, for each j <= i, the innermost dot product
# sum_k A[i][k]*A[j][k] is computed with 8-wide AVX/FMA (4 accumulator
# vectors to hide latency), with 16-element blocks, then 8-element
# blocks, then a scalar tail. The result is combined with beta*C[i][j]
# and alpha via a scalar FMA and stored back. Entries with j > i are
# never written.
#
# GNU assembler, AT&T syntax, x86-64 System V, no external calls.

    .text
    .globl syrk
    .type syrk, @function
    .align 16
syrk:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp

    # Args: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx
    mov  %rdi, %r15                 # r15 = n
    mov  %rsi, %r14                 # r14 = m
    mov  %rdx, %rbx                 # rbx = C
    mov  %rcx, %r12                 # r12 = A

    # Broadcast alpha and beta via stack memory (AVX vbroadcastsd
    # requires a memory source operand).
    vmovsd %xmm0, (%rsp)
    vmovsd %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm8      # ymm8 = alpha (all lanes)
    vbroadcastsd 8(%rsp), %ymm9     # ymm9 = beta  (all lanes)

    xor  %r13d, %r13d               # r13 = i = 0
.Liloop:
    # rsi = crow = C + i*n (elements)
    mov  %r13, %rax
    imul %r15, %rax
    lea  (%rbx, %rax, 8), %rsi      # rsi = C + i*n*8 bytes

    # rdi = arow = A + i*m (elements)
    mov  %r13, %rax
    imul %r14, %rax
    lea  (%r12, %rax, 8), %rdi      # rdi = A + i*m*8 bytes

    mov  %r12, %rcx                 # rcx = brow = A + j*m*8, starts at row 0
    xor  %ebp, %ebp                 # rbp = j = 0

.Ljloop:
    # ---- dot = sum_k A[i][k] * A[j][k] (vectorized over k) ----
    vxorpd %ymm0, %ymm0, %ymm0      # accumulators
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm6, %ymm6, %ymm6      # scalar-tail accumulator (lane 0)

    mov  %rdi, %r8                  # r8 = pa (row i of A)
    mov  %rcx, %r9                  # r9 = pb (row j of A)

    # Split m into 16-element blocks (4 ymm pairs = 128 bytes each),
    # then 8-element blocks, then a scalar tail.
    mov  %r14, %r10                 # r10 = remaining = m
    mov  %r10, %r11
    shr  $4, %r11                   # r11 = number of 16-element blocks
    and  $15, %r10                  # r10 = remainder (0..15)

    test %r11, %r11
    jz   .Lk8
.Lk16:
    vmovupd (%r8),  %ymm4
    vmovupd (%r9),  %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%r8), %ymm4
    vmovupd 32(%r9), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%r8), %ymm4
    vmovupd 64(%r9), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd 96(%r8), %ymm4
    vmovupd 96(%r9), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3
    add  $128, %r8
    add  $128, %r9
    dec  %r11
    jnz  .Lk16

.Lk8:
    mov  %r10, %r11
    shr  $3, %r11                   # number of trailing 8-element blocks
    and  $7, %r10                   # scalar tail length
    test %r11, %r11
    jz   .Ltail
.Lk8l:
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    add  $64, %r8
    add  $64, %r9
    dec  %r11
    jnz  .Lk8l

.Ltail:
    test %r10, %r10
    jz   .Lreduce
.Ltaill:
    vmovsd (%r8), %xmm4
    vmovsd (%r9), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm6 # xmm6 += a*b (scalar tail)
    add  $8, %r8
    add  $8, %r9
    dec  %r10
    jnz  .Ltaill

.Lreduce:
    # Horizontally reduce the four accumulators to a scalar in xmm0
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm0, %xmm7
    vaddpd %xmm7, %xmm0, %xmm0
    vextractf128 $1, %ymm2, %xmm7
    vaddpd %xmm7, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # both lanes = full vector sum
    vaddsd %xmm6, %xmm0, %xmm0      # add scalar-tail contribution

    # ---- C[i][j] = beta*C[i][j] + alpha*dot ----
    vmulsd %xmm8, %xmm0, %xmm0      # alpha * dot
    vmovsd (%rsi), %xmm1            # c = C[i][j]
    vfmadd132sd %xmm9, %xmm0, %xmm1 # c = beta*c + alpha*dot
    vmovsd %xmm1, (%rsi)            # store back (only for j <= i)

    add  $8, %rsi                   # next C element
    lea  (%rcx, %r14, 8), %rcx      # brow advances one row (m doubles)
    inc  %rbp                       # j++
    cmp  %r13, %rbp
    jle  .Ljloop                    # while (j <= i)

    inc  %r13                       # i++
    cmp  %r15, %r13
    jl   .Liloop                    # while (i < n)

    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size syrk, .-syrk
