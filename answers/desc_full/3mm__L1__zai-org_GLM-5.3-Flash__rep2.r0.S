# mm3.S — G = (A*B) * (C*D)
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
# Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
# Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# GNU assembler, AT&T syntax, x86-64 System V.  Uses SSE2 only.
# E and F are used as scratch; G is written directly.

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# Macro: MM3MAT dst, src1, src2, M, N, P
#   Computes dst (M x N) = src1 (M x P) * src2 (P x N), row-major, unaligned.
#   Two columns at a time with SSE2; a scalar path handles the odd tail
#   column.  All M/N/P >= 1.
#
#   Register usage inside the macro:
#     rdi = dst base, rsi = src2 base, rdx = src1 base
#     rax = scratch, rcx = P
#     r8  = i (row index), r9 = N (columns), r10 = M (rows)
#     rbx = current src1 row base, r11 = current dst row base
#     r12 = running src1 pointer, r13 = j (column index)
#     r14 = running src2 pointer, r15 = k loop counter
# ---------------------------------------------------------------------------
.macro MM3MAT dst, src1, src2, M, N, P
    movq    \M, %r10                    # r10 = M (rows of dst)
    movq    \N, %r9                     # r9  = N (columns of dst)
    movq    \P, %rcx                    # rcx = P (inner dimension)
    movq    \src1, %rdx                 # rdx = src1 base
    movq    \src2, %rsi                 # rsi = src2 base
    movq    \dst, %rdi                  # rdi = dst base

    xorl    %r8d, %r8d                  # i = 0
.Lmm_row\@:
    movq    %r9, %rax                   # dst row base = dst + i*N*8
    imulq   %r8, %rax
    leaq    (%rdi,%rax,8), %r11
    movq    %rcx, %rax                  # src1 row base = src1 + i*P*8
    imulq   %r8, %rax
    leaq    (%rdx,%rax,8), %rbx

    xorl    %r13d, %r13d                # j = 0
.Lmm_col\@:
    movq    %r9, %rax                   # remaining = N - j
    subq    %r13, %rax
    cmpq    $2, %rax
    jl      .Lmm_tail\@

    # --- process two columns j and j+1 together -------------------------
.Lmm_pair\@:
    leaq    (%rsi,%r13,8), %r14         # r14 = &src2[0][j]
    movq    %rbx, %r12                  # r12 = &src1[i][0]
    xorpd   %xmm1, %xmm1                # acc = {0.0, 0.0}
    movq    %rcx, %r15                  # k = P
.Lmm_k2\@:
    movsd   (%r12), %xmm0               # a = src1[i][k]
    unpcklpd %xmm0, %xmm0               # broadcast a to both lanes
    movupd  (%r14), %xmm2               # {src2[k][j], src2[k][j+1]}
    mulpd   %xmm2, %xmm0
    addpd   %xmm0, %xmm1                # acc += a * b_pair
    addq    $8, %r12                    # next element of src1 row
    leaq    (%r14,%r9,8), %r14          # src2 pointer += N*8 (next row)
    decq    %r15
    jne     .Lmm_k2\@
    movupd  %xmm1, (%r11,%r13,8)        # store both dst columns
    addq    $2, %r13
    jmp     .Lmm_col\@

    # --- odd tail column -------------------------------------------------
.Lmm_tail\@:
    movq    %r9, %rax
    subq    %r13, %rax
    jz      .Lmm_done\@                 # remaining == 0 -> row finished
    leaq    (%rsi,%r13,8), %r14         # r14 = &src2[0][j]
    movq    %rbx, %r12                  # r12 = &src1[i][0]
    xorpd   %xmm1, %xmm1                # acc = 0.0
    movq    %rcx, %r15                  # k = P
.Lmm_k1\@:
    movsd   (%r12), %xmm0               # a = src1[i][k]
    movsd   (%r14), %xmm2               # b = src2[k][j]
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1                # acc += a * b
    addq    $8, %r12
    leaq    (%r14,%r9,8), %r14          # src2 pointer += N*8 (next row)
    decq    %r15
    jne     .Lmm_k1\@
    movsd   %xmm1, (%r11,%r13,8)        # store dst column
.Lmm_done\@:
    incq    %r8                         # i++
    cmpq    %r10, %r8
    jb      .Lmm_row\@
.endm

# ---------------------------------------------------------------------------
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Save sizes and the E pointer in the local stack frame.
    # (%rsp)=ni, 8(%rsp)=nj, 16(%rsp)=nk, 24(%rsp)=nl, 32(%rsp)=nm, 40(%rsp)=E
    movq    %rdi, (%rsp)                # ni
    movq    %rsi, 8(%rsp)               # nj
    movq    %rdx, 16(%rsp)              # nk
    movq    %rcx, 24(%rsp)              # nl
    movq    %r8, 32(%rsp)               # nm
    movq    %r9, 40(%rsp)               # E

    # Stack arguments (relative to %rbp):
    #   16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G

    # --- Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj) ---
    MM3MAT  40(%rsp), 16(%rbp), 24(%rbp), (%rsp), 8(%rsp), 16(%rsp)

    # --- Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl) ---
    MM3MAT  32(%rbp), 40(%rbp), 48(%rbp), 8(%rsp), 24(%rsp), 32(%rsp)

    # --- Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl) ---
    MM3MAT  56(%rbp), 40(%rsp), 32(%rbp), (%rsp), 24(%rsp), 8(%rsp)

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, . - mm3
