/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *   G = (A * B) * (C * D)
 *
 *   A : ni x nk     B : nk x nj     E : ni x nj
 *   C : nj x nm     D : nm x nl     F : nj x nl
 *   G : ni x nl
 *
 * All matrices are row major (element (i,j) of a matrix with c columns
 * lives at i*c + j).  Everything is computed with AVX (256 bit vectors,
 * 4 doubles); the innermost loop accumulates a dot product over rows of
 * the left operand while streaming a block of columns of the right one.
 */

        .text

# ----------------------------------------------------------------------
# MATMUL <tag>
#
#   C (nrow x ncol) = A (nrow x ninner) * B (ninner x ncol)
#
#   %rdi = nrow    (number of rows of A and C)
#   %rsi = ncol    (number of columns of B and C = row stride of B, C)
#   %rdx = ninner  (summation dimension = row stride of A)
#   %rcx = pA, %r8 = pB, %r9 = pC
#
# Takes 1..3 columns per tail so that every column of C is written
# exactly once and in the same order as a naive scalar implementation.
# Uses callee-saved registers rbx, rbp, r12 - r14 as scratch.
# ----------------------------------------------------------------------
        .macro  MATMUL tag

        testq   %rdi,%rdi
        jle     \tag\()_alldone

        leaq    (,%rsi,8),%r14          # row stride of B and C in bytes
        leaq    (,%rdx,8),%r13          # row stride of A in bytes

\tag\()_row:
        movq    %rsi,%r11               # columns still to do in this row
        movq    %r9, %rax               # running output pointer (C row + j)
        movq    %r8, %rbx               # running pointer into row 0 of B

# --- blocks of 8 columns (2 x ymm) ---------------------------------
\tag\()_b8:
        cmpq    $8,%r11
        jl      \tag\()_b4
        subq    $8,%r11
        vxorpd  %ymm0,%ymm0,%ymm0
        vxorpd  %ymm1,%ymm1,%ymm1
        movq    %rcx,%r10               # running pointer into the A row
        movq    %rbx,%r12               # running pointer into B
        movq    %rdx,%rbp               # k counter
\tag\()_k8:
        vbroadcastsd    (%r10),%ymm2    # A[i,k]
        addq    $8,%r10
        vmovupd (%r12),%ymm3            # B[k,j .. j+3]
        vmovupd 32(%r12),%ymm4          # B[k,j+4 .. j+7]
        addq    %r14,%r12
        vmulpd  %ymm2,%ymm3,%ymm3
        vmulpd  %ymm2,%ymm4,%ymm4
        vaddpd  %ymm3,%ymm0,%ymm0
        vaddpd  %ymm4,%ymm1,%ymm1
        decq    %rbp
        jnz     \tag\()_k8
        vmovupd %ymm0,(%rax)
        vmovupd %ymm1,32(%rax)
        addq    $64,%rax
        addq    $64,%rbx
        jmp     \tag\()_b8

# --- blocks of 4 columns (1 x ymm) ---------------------------------
\tag\()_b4:
        cmpq    $4,%r11
        jl      \tag\()_b2
        subq    $4,%r11
        vxorpd  %ymm0,%ymm0,%ymm0
        movq    %rcx,%r10
        movq    %rbx,%r12
        movq    %rdx,%rbp
\tag\()_k4:
        vbroadcastsd    (%r10),%ymm2
        addq    $8,%r10
        vmovupd (%r12),%ymm3
        addq    %r14,%r12
        vmulpd  %ymm2,%ymm3,%ymm3
        vaddpd  %ymm3,%ymm0,%ymm0
        decq    %rbp
        jnz     \tag\()_k4
        vmovupd %ymm0,(%rax)
        addq    $32,%rax
        addq    $32,%rbx
        jmp     \tag\()_b8

# --- blocks of 2 columns (1 x xmm) ---------------------------------
\tag\()_b2:
        cmpq    $2,%r11
        jl      \tag\()_tail
        subq    $2,%r11
        vxorpd  %xmm0,%xmm0,%xmm0
        movq    %rcx,%r10
        movq    %rbx,%r12
        movq    %rdx,%rbp
\tag\()_k2:
        vmovddup        (%r10),%xmm2    # A[i,k] duplicated
        addq    $8,%r10
        vmovupd (%r12),%xmm3            # B[k,j .. j+1]
        addq    %r14,%r12
        vmulpd  %xmm2,%xmm3,%xmm3
        vaddpd  %xmm3,%xmm0,%xmm0
        decq    %rbp
        jnz     \tag\()_k2
        vmovupd %xmm0,(%rax)
        addq    $16,%rax
        addq    $16,%rbx
        jmp     \tag\()_b8

# --- last column(s), one at a time ---------------------------------
\tag\()_tail:
        testq   %r11,%r11
        jz      \tag\()_nextrow
\tag\()_col:
        movq    %rcx,%r10
        movq    %rbx,%r12
        movq    %rdx,%rbp
        vxorpd  %xmm0,%xmm0,%xmm0
\tag\()_k1:
        vmovsd  (%r10),%xmm2
        vmovsd  (%r12),%xmm3
        addq    $8,%r10
        addq    %r14,%r12
        vmulsd  %xmm2,%xmm3,%xmm2
        vaddsd  %xmm2,%xmm0,%xmm0
        decq    %rbp
        jnz     \tag\()_k1
        vmovsd  %xmm0,(%rax)
        addq    $8,%rax
        addq    $8,%rbx
        decq    %r11
        jnz     \tag\()_col

\tag\()_nextrow:
        addq    %r13,%rcx               # next row of A
        movq    %rax,%r9                # rax already points at the next row of C
        decq    %rdi
        jnz     \tag\()_row

\tag\()_alldone:
        .endm

# ======================================================================
        .align  16
        .globl  mm3
        .type   mm3,@function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        subq    $64,%rsp

        # parameters that are needed later (stack args move down by 40+64)
        movq    %rdi,  0(%rsp)          # ni
        movq    %rsi,  8(%rsp)          # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8,  32(%rsp)          # nm
        movq    %r9,  40(%rsp)          # E

        # ---- E = A * B  (ni x nk) * (nk x nj) -> ni x nj --------------
        movq     0(%rsp),%rdi           # nrow   = ni
        movq     8(%rsp),%rsi           # ncol   = nj
        movq    16(%rsp),%rdx           # ninner = nk
        movq   112(%rsp),%rcx           # pA = A
        movq   120(%rsp),%r8            # pB = B
        movq    40(%rsp),%r9            # pC = E
        MATMUL  t1

        # ---- F = C * D  (nj x nm) * (nm x nl) -> nj x nl --------------
        movq     8(%rsp),%rdi           # nrow   = nj
        movq    24(%rsp),%rsi           # ncol   = nl
        movq    32(%rsp),%rdx           # ninner = nm
        movq   136(%rsp),%rcx           # pA = C
        movq   144(%rsp),%r8            # pB = D
        movq   128(%rsp),%r9            # pC = F
        MATMUL  t2

        # ---- G = E * F  (ni x nj) * (nj x nl) -> ni x nl -------------
        movq     0(%rsp),%rdi           # nrow   = ni
        movq    24(%rsp),%rsi           # ncol   = nl
        movq     8(%rsp),%rdx           # ninner = nj
        movq    40(%rsp),%rcx           # pA = E
        movq   128(%rsp),%r8            # pB = F
        movq   152(%rsp),%r9            # pC = G
        MATMUL  t3

        addq    $64,%rsp
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size   mm3,.-mm3

        .section .note.GNU-stack,"",@progbits
