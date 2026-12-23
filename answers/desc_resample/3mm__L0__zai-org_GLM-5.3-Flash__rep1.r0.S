# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes E = A*B (ni x nk * nk x nj),
#          F = C*D (nj x nm * nm x nl),
#          G = E*F (ni x nj * nj x nl).
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (no AVX-512, no FMA3).

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

# ---------------------------------------------------------------------------
# MACRO MATMUL_KERNEL
#   C(m x p) = A(m x n) * B(n x p), all row-major double.
#   Inputs:  %rdi = m, %rsi = n, %rdx = p,
#            %rcx = A, %r8 = B, %r9 = C
#   Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, rbx, rbp, r12-r15,
#             xmm0-2, xmm7, ymm0-2, ymm7
#   Strategy: for each row of A, walk columns of C in chunks of 4;
#   zero the 4-wide accumulator, then for each k broadcast A[i][k] and
#   multiply-add over the 4 B values in that row chunk. Remainder
#   columns (< 4) handled scalar.
# ---------------------------------------------------------------------------
.macro MATMUL_KERNEL
    movq    %rdx, %r13
    shlq    $3, %r13            # %r13 = p*8  (bytes per row of B / C)
    movq    %rsi, %r14
    shlq    $3, %r14            # %r14 = n*8  (bytes per row of A)
    vpxor   %xmm7, %xmm7, %xmm7 # zero (full ymm7)
.Lrow\@:
    movq    %rdx, %rbx          # %rbx = columns remaining in this row
    xorl    %r15d, %r15d        # %r15 = byte offset of current chunk
.Lchunk\@:
    cmpq    $4, %rbx
    jb      .Lsrem\@
    # ---- vector chunk of 4 columns at byte offset %r15 ----
    xorl    %r12d, %r12d        # k = 0
    leaq    (%r8,%r15), %rbp    # %rbp -> B[k][cc]
    vxorps  %ymm0, %ymm0, %ymm0 # 4-wide accumulator = 0
.Lvin\@:
    vbroadcastsd (%rcx,%r12,8), %ymm1   # A[i][k] in all lanes
    vmulpd  (%rbp), %ymm1, %ymm2        # A[i][k] * B[k][cc..cc+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    %r13, %rbp                  # next row of B
    incq    %r12
    cmpq    %rsi, %r12
    jb      .Lvin\@
    vmovupd %ymm0, (%r9,%r15)           # store 4 results of row i
    subq    $4, %rbx
    addq    $32, %r15
    jmp     .Lchunk\@
.Lsrem\@:
    # ---- scalar tail: %rbx in 0..3 columns at byte offset %r15 ----
    testq   %rbx, %rbx
    jz      .Lrowend\@
    leaq    (%r9,%r15), %rbp
    movq    %rbx, %r11
.Lsz\@:
    vmovsd  %xmm7, (%rbp)               # zero C[i][cc+t]
    addq    $8, %rbp
    decq    %r11
    jnz     .Lsz\@
    xorl    %r12d, %r12d                # k = 0
    leaq    (%r8,%r15), %rbp            # %rbp -> B[k][cc]
.Lsk\@:
    vmovsd  (%rcx,%r12,8), %xmm1        # A[i][k]
    leaq    (%r9,%r15), %r10            # %r10 -> C[i][cc]
    movq    %rbx, %r11                  # t counter
.Lst\@:
    vmovsd  (%rbp), %xmm2               # B[k][cc+t]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2        # += accumulated value
    vmovsd  %xmm2, (%r10)               # store back
    addq    $8, %r10
    addq    $8, %rbp
    decq    %r11
    jnz     .Lst\@
    # advance %rbp to B[k+1][cc]: subtract rbx*8, add row stride
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %r13, %rbp
    subq    %rax, %rbp
    incq    %r12
    cmpq    %rsi, %r12
    jb      .Lsk\@
.Lrowend\@:
    addq    %r14, %rcx                  # next row of A
    addq    %r13, %r9                   # next row of C
    decq    %rdi
    jnz     .Lrow\@
.endm

# ---------------------------------------------------------------------------
# mm3
# ---------------------------------------------------------------------------
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi                        # ni
    pushq   %rsi                        # nj
    pushq   %rdx                        # nk
    pushq   %rcx                        # nl
    pushq   %r8                         # nm
    pushq   %r9                         # E
    # Stack after pushes:
    #   0:r9(E) 8:r8(nm) 16:rcx(nl) 24:rdx(nk) 32:rsi(nj) 40:rdi(ni)
    #   48:r15 56:r14 64:r13 72:r12 80:rbp 88:rbx 96:ret
    #   104:A 112:B 120:F 128:C 136:D 144:G

    # ---- E = A * B : (ni x nk) * (nk x nj) ----
    movq    40(%rsp), %rdi
    movq    24(%rsp), %rsi
    movq    32(%rsp), %rdx
    movq    104(%rsp), %rcx
    movq    112(%rsp), %r8
    movq    0(%rsp), %r9
    MATMUL_KERNEL

    # ---- F = C * D : (nj x nm) * (nm x nl) ----
    movq    32(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    128(%rsp), %rcx
    movq    136(%rsp), %r8
    movq    120(%rsp), %r9
    MATMUL_KERNEL

    # ---- G = E * F : (ni x nj) * (nj x nl) ----
    movq    40(%rsp), %rdi
    movq    32(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    0(%rsp), %rcx
    movq    120(%rsp), %r8
    movq    144(%rsp), %r9
    MATMUL_KERNEL

    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rsi
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@prologue
