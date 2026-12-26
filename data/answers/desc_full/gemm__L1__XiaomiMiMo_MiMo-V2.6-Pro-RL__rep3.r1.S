# gemm: C = beta*C + alpha*A*B   (all matrices row-major)
#
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B);
#
# System V AMD64:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Persistent state:
#   rbx = nj, rbp = nk
#   r12 = pointer to current row of C
#   r13 = pointer to current row of A
#   r14 = B (base pointer)
#   r15 = number of rows left
#   ymm14 = alpha broadcast, ymm15 = beta broadcast (never clobbered;
#           scalar code uses their lane-0 element via xmm14 / xmm15)
#
# Per row:
#   1) C row *= beta  (4-wide vector loop + scalar remainder)
#   2) column blocks of 8 (then 4) columns: accumulate over k in ymm
#      registers and add once to C
#   3) at most 3 remaining columns: scalar accumulation over k

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              # rbx = nj
        movq    %rdx, %rbp              # rbp = nk
        movq    %rcx, %r12              # r12 = C row pointer
        movq    %r8,  %r13              # r13 = A row pointer
        movq    %r9,  %r14              # r14 = B base
        movq    %rdi, %r15              # r15 = rows remaining

        vbroadcastsd %xmm0, %ymm14      # ymm14 = alpha (all lanes)
        vbroadcastsd %xmm1, %ymm15      # ymm15 = beta  (all lanes)

        testq   %r15, %r15
        jle     .Lexit

        .p2align 4
.Lrow:
        # ---------- (1) C[i][0..nj) *= beta ----------
        xorq    %rax, %rax              # j = 0
        movq    %rbx, %rdx
        andq    $-4, %rdx               # rdx = nj & ~3
        testq   %rdx, %rdx
        je      .Lbeta_tail
        .p2align 4
.Lbeta_vec:
        vmovupd (%r12,%rax,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rax,8)
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Lbeta_vec
.Lbeta_tail:
        cmpq    %rbx, %rax
        jae     .Lbeta_done
        vmovsd  (%r12,%rax,8), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rax,8)
        addq    $1, %rax
        jmp     .Lbeta_tail
.Lbeta_done:

        # ---------- (2) C[i][j] += sum_k (alpha*A[i][k]) * B[k][j] ----------
        xorq    %rax, %rax              # j = 0
        .p2align 4

        # ---- 8 columns at a time ----
.Lj8:
        movq    %rbx, %rdx
        subq    %rax, %rdx              # columns still remaining
        cmpq    $8, %rdx
        jb      .Lj4

        vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1 = 0
        movq    %r13, %rsi              # A row cursor
        movq    %r14, %rdi              # B cursor
        movq    %rbp, %rcx              # k counter
        testq   %rcx, %rcx
        je      .Lj8_store
        .p2align 4
.Lk8:
        vmovsd  (%rsi), %xmm2           # A[i][k]
        vmulsd  %xmm14, %xmm2, %xmm2    # alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2

        vmovupd  0(%rdi,%rax,8), %ymm3  # B[k][j..j+3]
        vmulpd   %ymm2, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm0, %ymm0

        vmovupd  32(%rdi,%rax,8), %ymm3 # B[k][j+4..j+7]
        vmulpd   %ymm2, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm1, %ymm1

        addq    $8, %rsi                # next row of A
        leaq    (%rdi,%rbx,8), %rdi     # next row of B
        decq    %rcx
        jnz     .Lk8
.Lj8_store:
        vmovupd (%r12,%rax,8), %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3     # acc + beta*C
        vmovupd %ymm3, (%r12,%rax,8)

        vmovupd 32(%r12,%rax,8), %ymm3
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, 32(%r12,%rax,8)

        addq    $8, %rax
        jmp     .Lj8

        # ---- 4 columns ----
.Lj4:
        cmpq    $4, %rdx
        jb      .Lj_scalar

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r13, %rsi
        movq    %r14, %rdi
        movq    %rbp, %rcx
        testq   %rcx, %rcx
        je      .Lj4_store
        .p2align 4
.Lk4:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vbroadcastsd %xmm2, %ymm2

        vmovupd 0(%rdi,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        addq    $8, %rsi
        leaq    (%rdi,%rbx,8), %rdi
        decq    %rcx
        jnz     .Lk4
.Lj4_store:
        vmovupd (%r12,%rax,8), %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r12,%rax,8)

        addq    $4, %rax
        jmp     .Lj8

        # ---------- (3) remaining < 4 columns ----------
.Lj_scalar:
        cmpq    %rbx, %rax
        jae     .Lnext_row
        .p2align 4
.Lj_col:
        vxorpd  %xmm3, %xmm3, %xmm3     # acc = 0
        movq    %r13, %rsi              # A row cursor
        movq    %r14, %rdi              # B cursor
        movq    %rbp, %rcx              # k counter
        testq   %rcx, %rcx
        je      .Lj_col_store
        .p2align 4
.Lk1:
        vmovsd  (%rsi), %xmm2           # A[i][k]
        vmulsd  %xmm14, %xmm2, %xmm2    # alpha * A[i][k]
        vmovsd  (%rdi,%rax,8), %xmm4    # B[k][j]
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $8, %rsi
        leaq    (%rdi,%rbx,8), %rdi
        decq    %rcx
        jnz     .Lk1
.Lj_col_store:
        vmovsd  (%r12,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4     # acc + beta*C
        vmovsd  %xmm4, (%r12,%rax,8)

        addq    $1, %rax
        cmpq    %rbx, %rax
        jb      .Lj_col

        # ---------- next row ----------
.Lnext_row:
        leaq    (%r12,%rbx,8), %r12     # C row += nj
        leaq    (%r13,%rbp,8), %r13     # A row += nk
        decq    %r15
        jne     .Lrow

.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
