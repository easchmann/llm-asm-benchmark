# syrk: C = alpha * A * A^T + beta * C  (lower triangle of C, incl. diagonal)
#
#   void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
#
# Calling convention (System V AMD64):
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register map:
#   rdi = n (never modified)          rsi = m (never modified)
#   rbx = m & -4  (vector limit)      -- callee saved
#   r9  = pointer to current row of C (advances by 8*n)
#   rdx = row index i (reused after C is copied to r9)
#   r8  = pointer to row i of A (advances by 8*m)
#   r10 = pointer to row j of A (restarts at A for every i)
#   r11 = j                           rax = k
#   xmm0 = alpha, xmm1 = beta         ymm2 = vector accumulator, ymm3/xmm3 = temp
#
# C row-major: element (i,j) of a matrix with c columns is at i*c + j.
# Only j <= i is read from / written to C; the upper triangle is untouched.

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx                  # callee-saved
    vzeroupper

    movq    %rsi, %rbx
    andq    $-4, %rbx             # rbx = m & ~3 : number of k handled by AVX

    movq    %rdx, %r9             # r9 = C (current output row)
    movq    %rcx, %r8             # r8 = A (current row i)
    xorq    %rdx, %rdx            # i = 0

.Lrow_i:
    cmpq    %rdi, %rdx            # while (i < n)
    jge     .Ldone

    movq    %rcx, %r10            # r10 = A row j, j = 0
    xorq    %r11, %r11

.Lcol_j:
    cmpq    %rdx, %r11            # for (j = 0; j <= i; ++j)
    jg      .Lnext_i              # j > i  ->  row i finished

    # ---- d = dot(A[i], A[j]) over k = 0 .. m-1 ----
    vxorpd  %ymm2, %ymm2, %ymm2   # vector accumulator = 0
    xorq    %rax, %rax            # k = 0

    cmpq    %rbx, %rax
    jge     .Lreduce              # m < 4 : skip the vector part

.Lvec:                            # k < rbx, 4 elements per iteration
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec

.Lreduce:                         # horizontal sum: 4 lanes -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   # xmm2[0] = sum of vector part

    cmpq    %rsi, %rax            # scalar tail, k = rbx .. m-1
    jge     .Lstore

.Lscal:
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lscal

.Lstore:                          # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2   # alpha * d
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    addq    $1, %r11              # next column j
    leaq    (%r10,%rsi,8), %r10   # point at A row j+1  (+8*m)
    jmp     .Lcol_j

.Lnext_i:
    addq    $1, %rdx              # next row i
    leaq    (%r9,%rdi,8), %r9     # next row of C (+8*n)
    leaq    (%r8,%rsi,8), %r8     # next row i of A (+8*m)
    jmp     .Lrow_i

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
