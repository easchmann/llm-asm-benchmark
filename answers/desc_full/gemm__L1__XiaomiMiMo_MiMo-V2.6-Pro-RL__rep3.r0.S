# gemm: C = beta*C + alpha*A*B   (row-major matrices)
#
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV x86-64: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#              rcx=C, r8=A, r9=B
#
# Strategy
#   Rows are processed two at a time (last row may be processed "as a pair"
#   with both row pointers aliased to the same row).
#   For each row-pair, column blocks of 16 doubles are computed with an
#   AVX2 micro kernel that keeps 4 accumulators per row in ymm0..ymm7, so
#   C is read/written only once per block.  The remaining columns (< 16)
#   are handled by a compact scalar routine (macro), which is also used for
#   the whole row when nj < 16.
#
#   Register use (persistent):
#     rbx = nj, rbp = nk, r14 = B, r12 = C row ptr, r13 = A row ptr,
#     r15 = rows remaining, xmm0 = alpha, ymm15 = broadcast(beta)

        .macro  GEMM_TAIL Arow, Crow
        # ---- C[j .. j+len) *= beta ----
        movq    %\Crow, %rsi
        movq    %r11, %rcx
.Ls\@:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rcx
        jnz     .Ls\@
        # ---- C[j .. j+len) += (alpha*A[i][k]) * B[k][j .. j+len) ----
        movq    %rbp, %rcx
        testq   %rcx, %rcx
        je      .Lke\@
        movq    %\Arow, %rdi
.Lkt\@:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        movq    %\Crow, %rsi
        movq    %r10, %rdx
        xorq    %rax, %rax
.Lct\@:
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%rsi,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi,%rax,8)
        incq    %rax
        cmpq    %r11, %rax
        jne     .Lct\@
        addq    $8, %rdi
        leaq    (%rdx,%rbx,8), %rdx
        decq    %rcx
        jnz     .Lkt\@
.Lke\@:
        .endm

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
        movq    %r9,  %r14              # r14 = B
        movq    %rcx, %r12              # r12 = C (row pointer)
        movq    %r8,  %r13              # r13 = A (row pointer)
        movq    %rdi, %r15              # r15 = rows remaining
        vbroadcastsd %xmm1, %ymm15      # ymm15 = beta broadcast

        testq   %r15, %r15
        jle     .Ldone

        .p2align 4
row_loop:
        leaq    (%r13,%rbp,8), %r8      # A1 = A0 + nk
        leaq    (%r12,%rbx,8), %r9      # C1 = C0 + nj
        cmpq    $2, %r15
        jge     .Lrow_ok
        movq    %r13, %r8               # single leftover row: alias row 1
        movq    %r12, %r9               # to row 0 (identical results)
.Lrow_ok:
        xorq    %rax, %rax              # j = 0

        .p2align 4
col_loop:
        movq    %rbx, %rdx
        subq    %rax, %rdx              # rdx = nj - j
        cmpq    $16, %rdx
        jb      .Lcols_tail

        # ---------- fast kernel: 16 columns x 2 rows ----------
        vmovupd  0(%r12,%rax,8), %ymm0
        vmovupd 32(%r12,%rax,8), %ymm1
        vmovupd 64(%r12,%rax,8), %ymm2
        vmovupd 96(%r12,%rax,8), %ymm3
        vmulpd   %ymm15, %ymm0, %ymm0
        vmulpd   %ymm15, %ymm1, %ymm1
        vmulpd   %ymm15, %ymm2, %ymm2
        vmulpd   %ymm15, %ymm3, %ymm3

        vmovupd  0(%r9,%rax,8), %ymm4
        vmovupd 32(%r9,%rax,8), %ymm5
        vmovupd 64(%r9,%rax,8), %ymm6
        vmovupd 96(%r9,%rax,8), %ymm7
        vmulpd   %ymm15, %ymm4, %ymm4
        vmulpd   %ymm15, %ymm5, %ymm5
        vmulpd   %ymm15, %ymm6, %ymm6
        vmulpd   %ymm15, %ymm7, %ymm7

        movq    %r13, %rcx              # A0 cursor
        movq    %r8,  %rsi              # A1 cursor
        leaq    (%r14,%rax,8), %rdi     # B cursor (column block)
        movq    %rbp, %rdx              # k counter
        testq   %rdx, %rdx
        je      .Lkdone

        .p2align 4
.Lkloop:
        vmovsd   (%rcx), %xmm12
        vmulsd   %xmm0, %xmm12, %xmm12
        vbroadcastsd %xmm12, %ymm12
        vmovsd   (%rsi), %xmm13
        vmulsd   %xmm0, %xmm13, %xmm13
        vbroadcastsd %xmm13, %ymm13

        vmovupd  0(%rdi), %ymm8
        vmulpd   %ymm12, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm0, %ymm0
        vmulpd   %ymm13, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm4, %ymm4

        vmovupd 32(%rdi), %ymm8
        vmulpd   %ymm12, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm1, %ymm1
        vmulpd   %ymm13, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm5, %ymm5

        vmovupd 64(%rdi), %ymm8
        vmulpd   %ymm12, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm2, %ymm2
        vmulpd   %ymm13, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm6, %ymm6

        vmovupd 96(%rdi), %ymm8
        vmulpd   %ymm12, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm3, %ymm3
        vmulpd   %ymm13, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm7, %ymm7

        addq    $8, %rcx
        addq    $8, %rsi
        leaq    (%rdi,%rbx,8), %rdi      # B row += nj
        decq    %rdx
        jnz     .Lkloop

.Lkdone:
        vmovupd %ymm0,  0(%r12,%rax,8)
        vmovupd %ymm1, 32(%r12,%rax,8)
        vmovupd %ymm2, 64(%r12,%rax,8)
        vmovupd %ymm3, 96(%r12,%rax,8)
        vmovupd %ymm4,  0(%r9,%rax,8)
        vmovupd %ymm5, 32(%r9,%rax,8)
        vmovupd %ymm6, 64(%r9,%rax,8)
        vmovupd %ymm7, 96(%r9,%rax,8)

        addq    $16, %rax
        jmp     col_loop

        # ---------- remaining columns ----------
.Lcols_tail:
        testq   %rdx, %rdx
        jz      .Lnext_row
        movq    %rdx, %r11              # tail length
        leaq    (%r14,%rax,8), %r10     # B + j
        GEMM_TAIL r13, r12              # row i
        cmpq    $2, %r15
        jl      .Lnext_row
        GEMM_TAIL r8, r9                # row i+1

.Lnext_row:
        leaq    (%r13,%rbp,8), %r13
        leaq    (%r13,%rbp,8), %r13     # A row += 2*nk
        leaq    (%r12,%rbx,8), %r12
        leaq    (%r12,%rbx,8), %r12     # C row += 2*nj
        subq    $2, %r15
        jg      row_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
