# gemm — x86-64 AVX/AVX2, GNU assembler, AT&T syntax, System V ABI
#
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = C[i][j]*beta + sum_k alpha*A[i][k]*B[k][j]
#
# Registers on entry:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Fixed bugs vs. previous version:
#   - the k counter is now re-initialized from nk at the start of every row
#     (it was left at 0 after the first row, breaking the k loop for i > 0)
#   - the scalar-tail walking pointers (C and B) are computed from the row
#     bases plus the vector-byte count, so they are correct even when the
#     vector pass runs zero times (nj < 4)
#   - the beta scalar tail now starts after the vector-scaled portion
#   - removed a stray conditional jump into the beta vector loop that used
#     flags from an unrelated instruction (caused an unbounded loop)

    .text
    .p2align 4
    .globl gemm
    .type  gemm, @function
gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # ymm15 = broadcast alpha (low lane xmm15 = scalar alpha)
    vbroadcastsd %xmm0, %ymm15
    # ymm14 = broadcast beta  (low lane xmm14 = scalar beta)
    vbroadcastsd %xmm1, %ymm14

    movq %rdx, %rbp                   # rbp = nk (kept across the whole function)
    shlq $3, %rsi                     # rsi = Sj = nj * 8 (C/B row stride in bytes)

    movq %rsi, %r10
    andq $-32, %r10                   # r10 = vector-pass bytes (floor(nj/4)*4 doubles)
    movq %rsi, %r11
    andq $31, %r11                    # r11 = scalar-tail bytes  (nj mod 4 doubles)

    movq %rdi, %rbx                   # rbx = i counter (ni down to 0)
    movq %r8,  %r13                   # r13 = walking A pointer (advanced 8 bytes per k;
                                      #      automatically lands on each new row start)
    movq %r9,  %r14                   # r14 = B base (row k re-derived each k)
    movq %rcx, %r15                   # r15 = current C row base

.Lrow_loop:                           # ---- one row i of C ----

    # (a) scale the C row by beta
    testq %r10, %r10
    jz .Lbeta_tail
    movq %r10, %rdx
    movq %r15, %rcx
.Lbeta_vec:
    vmovupd (%rcx), %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    addq $32, %rcx
    subq $32, %rdx
    jnz .Lbeta_vec
.Lbeta_tail:
    testq %r11, %r11
    jz .Lk_init
    movq %r11, %rdx
    leaq (%r15,%r10), %rcx            # start past the vector-scaled portion
.Lbeta_scalar:
    movsd  (%rcx), %xmm1
    mulsd  %xmm14, %xmm1
    movsd  %xmm1, (%rcx)
    addq $8, %rcx
    subq $8, %rdx
    jnz .Lbeta_scalar

    # (b) k loop: update the whole row with alpha*A[i][k]*B[k][:]
.Lk_init:
    movq %rbp, %r12                   # reset k counter for this row
.Lk:
    vmulsd (%r13), %xmm15, %xmm0      # xmm0 = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = broadcast; low lane still the scalar

    # main vector pass: 4 doubles of B / C per iteration
    testq %r10, %r10
    jz .Lk_tail
    movq %r10, %rdx
    movq %r15, %rcx                   # C walking pointer
    movq %r14, %r8                    # B walking pointer (row k)
.Lk_vec:
    vmovupd (%r8), %ymm1              # B[k][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rcx), %ymm2             # C[i][j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq $32, %rcx
    addq $32, %r8
    subq $32, %rdx
    jnz .Lk_vec

    # scalar tail: remaining nj mod 4 doubles
.Lk_tail:
    testq %r11, %r11
    jz .Lk_next
    movq %r11, %rdx
    leaq (%r15,%r10), %rcx            # C starts past the vector portion
    leaq (%r14,%r10), %r8             # B likewise
.Lk_scalar_l:
    movsd  (%r8), %xmm1               # B[k][j]
    mulsd  %xmm0, %xmm1               # a * B[k][j]
    movsd  (%rcx), %xmm2              # C[i][j]
    addsd  %xmm1, %xmm2
    movsd  %xmm2, (%rcx)
    addq $8, %rcx
    addq $8, %r8
    subq $8, %rdx
    jnz .Lk_scalar_l
.Lk_next:
    addq $8, %r13                     # next A element
    decq %r12
    jnz .Lk

    # (c) end of row
    addq %rsi, %r15                   # next C row base
    decq %rbx
    jnz .Lrow_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size gemm, .-gemm
