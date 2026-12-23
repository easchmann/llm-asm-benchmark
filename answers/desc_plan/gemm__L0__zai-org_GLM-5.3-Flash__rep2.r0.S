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

    # ymm15 = broadcast alpha (low lane = scalar alpha)
    vbroadcastsd %xmm0, %ymm15
    # ymm14 = broadcast beta  (low lane = scalar beta)
    vbroadcastsd %xmm1, %ymm14

    shlq $3, %rsi                     # rsi = Sj = nj * 8 (C/B row stride in bytes)

    movq %rsi, %r10
    andq $-32, %r10                   # r10 = vector-pass bytes (nj & ~3 doubles)
    movq %rsi, %r11
    andq $31, %r11                    # r11 = scalar-tail bytes  (nj mod 4 doubles)

    movq %rdi, %rbx                   # rbx = i counter (ni down to 0)
    movq %rdx, %r12                   # r12 = k counter (nk down to 0)
    movq %r8,  %r13                   # r13 = walking A pointer (never reset: advances
                                      #      nk*8 bytes per row automatically)
    movq %r9,  %r14                   # r14 = B base
    movq %rcx, %r15                   # r15 = current C row base

.Lrow_loop:                           # ---- one row i of C ----

    # (a) scale the C row by beta
    movq %r10, %rdx
    movq %r15, %rcx
    jnz .Lbeta_vec                    # ZF from the andq above? -> set explicitly:
    testq %r10, %r10
    jz .Lbeta_tail
.Lbeta_vec:
    vmovupd (%rcx), %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    addq $32, %rcx
    subq $32, %rdx
    jnz .Lbeta_vec
.Lbeta_tail:
    testq %r11, %r11
    jz  .Lk_loop
    movq %r11, %rdx
    movq %r15, %rcx
.Lbeta_scalar:
    movsd  (%rcx), %xmm1
    mulsd  %xmm14, %xmm1
    movsd  %xmm1, (%rcx)
    addq $8, %rcx
    subq $8, %rdx
    jnz .Lbeta_scalar

    # (b) k loop: update the whole row with alpha*A[i][k]*B[k][:]
.Lk_loop:
.Lk:
    vmulsd (%r13), %xmm15, %xmm0      # xmm0 = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = broadcast of the same value;
                                      # low lane still usable as the scalar

    # main vector pass: 4 doubles of B / C per iteration
    testq %r10, %r10
    jz .Lk_scalar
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
.Lk_scalar:
    testq %r11, %r11
    jz .Lk_next
    movq %r11, %rdx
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

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
    .size gemm, .-gemm
