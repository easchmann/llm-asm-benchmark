# ---------------------------------------------------------------------------
# mm3 - triple matrix product
#
#     E = A * B      (ni x nk) * (nk x nj) -> (ni x nj)
#     F = C * D      (nj x nm) * (nm x nl) -> (nj x nl)
#     G = E * F      (ni x nj) * (nj x nl) -> (ni x nl)
#
# All matrices are row-major doubles: element (i,j) of a c-column matrix
# lives at index i*c + j.  G is output only, E and F are scratch.  The
# three products share one generic kernel, instantiated three times
# inline via the MATMUL macro (no function calls anywhere).
#
# Register args (SysV): ni=%rdi nj=%rsi nk=%rdx nl=%rcx nm=%r8 E=%r9
# Stack args (in order after the 6 register args): A, B, F, C, D, G
# ---------------------------------------------------------------------------

        .text
        .globl  mm3
        .type   mm3, @function
        .p2align 5

# ---------------------------------------------------------------------------
# MATMUL moff, noff, koff, aoff, boff, coff
#
# Inline code:  C(m x n) = A(m x K) * B(K x n), row-major doubles.
# All operands are stack slots (offsets from %rsp):
#   moff -> m (rows of A / C)   noff -> n (cols of B / C)   koff -> K
#   aoff -> A                   boff -> B                  coff -> C
#
# SAXPY loop order (i outer, k middle, j inner and vectorized):
#   row i:  C row = A[i][0] * B row 0        (k == 0: store only, C is
#   for k = 1..K-1:                           never read -> garbage in C
#     C row += A[i][k] * B row k              is harmless)
# k is traversed in increasing order, so the sum order matches the
# scalar reference exactly.
#
# Register map:
#   %rbx rows left       %r12 k left (row)   %r13 K        %r14 n
#   %r15 B base          %rbp current C row  %rcx walks A  %r9 B row
#   %r10 C work pointer  %r11 j countdown    %ymm0 a       %ymm1/2 temp
# ---------------------------------------------------------------------------
        .macro MATMUL moff, noff, koff, aoff, boff, coff
        movq    \moff(%rsp), %rbx
        movq    \noff(%rsp), %r14
        movq    \koff(%rsp), %r13
        movq    \aoff(%rsp), %rcx
        movq    \boff(%rsp), %r15
        movq    \coff(%rsp), %rbp

        testq   %rbx, %rbx              # m == 0 -> nothing to do
        jz      .Ldone\@
        testq   %r13, %r13              # K == 0 -> nothing to do
        jz      .Ldone\@

.Lrow\@:
        movq    %r13, %r12              # k countdown for this row
        movq    %r15, %r9               # B row pointer, starts at row 0

        # ---- k == 0: C row = a * B row (pure store) ----
        vbroadcastsd (%rcx), %ymm0       # a = A[i][0]
        addq    $8, %rcx
        movq    %rbp, %r10
        movq    %r14, %r11
.Lst8\@:
        cmpq    $8, %r11
        jl      .Lst4\@
        vmovupd (%r9), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vmovupd %ymm1, (%r10)
        vmovupd 32(%r9), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm2
        vmovupd %ymm2, 32(%r10)
        addq    $64, %r9
        addq    $64, %r10
        subq    $8, %r11
        jmp     .Lst8\@
.Lst4\@:
        cmpq    $4, %r11
        jl      .Lst2\@
        vmovupd (%r9), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %r11
.Lst2\@:
        cmpq    $2, %r11
        jl      .Lst1\@
        vmovupd (%r9), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm1
        vmovupd %xmm1, (%r10)
        addq    $16, %r9
        addq    $16, %r10
        subq    $2, %r11
.Lst1\@:
        testq   %r11, %r11
        jz      .Lkdec\@
        vmovsd  (%r9), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1
        vmovsd  %xmm1, (%r10)
        addq    $8, %r9
        addq    $8, %r10

        # ---- k >= 1: C row += a * B row ----
.Lkdec\@:
        subq    $1, %r12
        jz      .Lrowend\@
.Lkloop\@:
        vbroadcastsd (%rcx), %ymm0       # a = A[i][k]
        addq    $8, %rcx
        movq    %rbp, %r10
        movq    %r14, %r11
.Lac8\@:
        cmpq    $8, %r11
        jl      .Lac4\@
        vmovupd (%r9), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  (%r10), %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        vmovupd 32(%r9), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm2
        vaddpd  32(%r10), %ymm2, %ymm2
        vmovupd %ymm2, 32(%r10)
        addq    $64, %r9
        addq    $64, %r10
        subq    $8, %r11
        jmp     .Lac8\@
.Lac4\@:
        cmpq    $4, %r11
        jl      .Lac2\@
        vmovupd (%r9), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  (%r10), %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %r11
.Lac2\@:
        cmpq    $2, %r11
        jl      .Lac1\@
        vmovupd (%r9), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm1
        vaddpd  (%r10), %xmm1, %xmm1
        vmovupd %xmm1, (%r10)
        addq    $16, %r9
        addq    $16, %r10
        subq    $2, %r11
.Lac1\@:
        testq   %r11, %r11
        jz      .Lknext\@
        vmovsd  (%r9), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1
        vaddsd  (%r10), %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)
        addq    $8, %r9
        addq    $8, %r10
.Lknext\@:
        subq    $1, %r12
        jnz     .Lkloop\@

.Lrowend\@:
        leaq    (%rbp, %r14, 8), %rbp   # advance C base to the next row
        subq    $1, %rbx
        jnz     .Lrow\@
.Ldone\@:
        .endm

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72, %rsp               # local frame, %rsp stays 16-aligned

        # Saved register args: 0 ni | 8 nj | 16 nk | 24 nl | 32 nm | 40 E
        # Stack args:        128 A | 136 B | 144 F | 152 C | 160 D | 168 G
        # (entry rsp pointed at the return address, so the stack args sit
        # at entry_rsp+8 ... entry_rsp+48, i.e. rsp+128 ... rsp+168 here)
        movq    %rdi, 0(%rsp)           # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8,  32(%rsp)          # nm
        movq    %r9,  40(%rsp)          # E

        # E = A (ni x nk) * B (nk x nj) -> E (ni x nj)
        MATMUL 0, 8, 16, 128, 136, 40
        # F = C (nj x nm) * D (nm x nl) -> F (nj x nl)
        MATMUL 8, 24, 32, 152, 160, 144
        # G = E (ni x nj) * F (nj x nl) -> G (ni x nl)
        MATMUL 0, 24, 8, 40, 144, 168

        vzeroupper
        addq    $72, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
