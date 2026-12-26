# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes  C = alpha*A*A^T + beta*C  on the lower triangle of C (j <= i).
# C is n x n, A is n x m, both row-major. Entries of C above the diagonal
# are left untouched.
#
# System V AMD64:  n = rdi, m = rsi, alpha = xmm0, beta = xmm1,
#                  C = rdx,  A = rcx
#
# Strategy: for each row i (0..n-1), for each column j (0..i), compute the
# dot product of row i of A and row j of A (vectorized 4 doubles at a time
# with AVX, remainder handled scalar), then write
#   C[i*n+j] = alpha*dot + beta*C[i*n+j].

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsi, %r10
    shl  $3, %r10              # r10 = row stride of A in bytes (m*8)
    mov  %rdi, %r15
    shl  $3, %r15              # r15 = row stride of C in bytes (n*8)

    xor  %r8d, %r8d            # r8 = i = 0
    mov  %rcx, %r12            # r12 = pointer to row i of A

.Li_loop:                      # ---- for i in 0 .. n-1 ----
    # r13 = &C[i][0] = C + i*(n*8)   (recomputed each row; do not
    #  carry a pointer across rows, since only the lower triangle
    #  of each row is written)
    mov  %r8, %r13
    imul %r15, %r13
    add  %rdx, %r13

    mov  %rcx, %rbx            # rbx = pointer to row j of A (starts at A)
    xor  %r9d, %r9d            # r9 = j = 0
.Lj_loop:                      # ---- for j in 0 .. i ----
    vxorpd %ymm2, %ymm2, %ymm2 # ymm2 = vector dot accumulator
    vxorpd %xmm3, %xmm3, %xmm3 # xmm3 = scalar dot accumulator (remainder)
    mov  %rsi, %r14            # r14 = k = m

.Lk_loop:                      # ---- vector part: 4 doubles per iter ----
    cmp  $4, %r14
    jl   .Lk_rem
    vmovupd -32(%r12,%r14,8), %ymm4   # A[i][k-4..k-1]
    vmovupd -32(%rbx,%r14,8), %ymm5   # A[j][k-4..k-1]
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    sub  $4, %r14
    jmp  .Lk_loop

.Lk_rem:                       # ---- scalar part: leftover k < 4 ----
    test %r14, %r14
    jz   .Lk_done
    dec  %r14
    vmovsd (%r12,%r14,8), %xmm4
    vmovsd (%rbx,%r14,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    jmp  .Lk_rem

.Lk_done:
    # horizontal sum of the 4 vector accumulator lanes -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2        # (v0+v2, v1+v3)
    vhaddpd %xmm2, %xmm2, %xmm2       # total sum
    vaddsd %xmm3, %xmm2, %xmm2        # add scalar remainder -> dot

    # C[i][j] = alpha*dot + beta*C_old[i][j]
    vmovsd (%r13), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5        # beta * C_old
    vmulsd %xmm0, %xmm2, %xmm2        # alpha * dot
    vaddsd %xmm5, %xmm2, %xmm2
    vmovsd %xmm2, (%r13)

    add  $8, %r13                     # next C element (same row)
    add  %r10, %rbx                   # next row of A
    inc  %r9
    cmp  %r8, %r9                     # j <= i ?
    jle  .Lj_loop

    add  %r10, %r12                   # A row i -> row i+1
    inc  %r8
    cmp  %rdi, %r8                    # i < n ?
    jl   .Li_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size syrk, .-syrk
