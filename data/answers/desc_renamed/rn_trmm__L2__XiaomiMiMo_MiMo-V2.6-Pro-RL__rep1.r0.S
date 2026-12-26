# ---------------------------------------------------------------------------
# tri_left_apply:
#
#     void tri_left_apply(double *X, long cols, const double *L,
#                         double factor, long dim)
#
#   System V AMD64:  rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
#
# Computes  X := factor * L^T * X
#
#   L : dim x dim, column-major, unit lower triangular (only the strict
#       lower part is used; the diagonal is implicitly 1).
#   X : dim x cols, column-major, overwritten in place.
#
# Working formula for one column x of X and row index i:
#
#     (L^T x)[i] = x[i] + sum_{k=i+1}^{dim-1} L[i*dim + k] * x[k]
#     x[i] := factor * (L^T x)[i]
#
# (L[i*dim + k] is element (k,i), a strictly lower triangular entry.)
#
# Rows are processed from i = 0 upwards.  Row i reads only rows >= i and
# writes only row i, so each column can be transformed in place.
#
# The dot product is taken along the row index, which is the leading
# dimension (contiguous) of both L column i and X column j, so a 256-bit AVX2
# kernel can be used.
#
# Registers:
#   r12 = dim, r14 = L base, r13 = current column of X, r15 = columns left
#   rbx = 8*dim        (byte distance between two columns of X)
#   rdx = 8*(dim+1)    (byte step of the pointer walking along L)
#   xmm15 = factor
#   rax = i, rcx = n, r8 = pL, r10 = pX, r9 = block counter
# ---------------------------------------------------------------------------

        .text
        .globl  tri_left_apply
        .type   tri_left_apply, @function

tri_left_apply:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vmovapd %xmm0, %xmm15              # keep factor in lane 0

        movq    %rcx, %r12                 # dim
        movq    %rdx, %r14                 # L
        movq    %rdi, %r13                 # current column of X
        movq    %rsi, %r15                 # cols left
        leaq    (,%rcx,8), %rbx            # 8*dim  : column stride
        leaq    8(,%rcx,8), %rdx           # 8*(dim+1): step of the L walker

        testq   %r15, %r15
        jz      .Ldone

        .p2align 4
.Lcol:                                   # for j = 0 .. cols-1
        xorq    %rax, %rax               # i = 0
        leaq    8(%r14), %r11            # &L[i*dim + i + 1] for i = 0

        .p2align 4
.Lrow:                                   # for i = 0 .. dim-1
        movq    %r12, %rcx
        subq    %rax, %rcx
        decq    %rcx                     # n = dim - i - 1

        movq    %r11, %r8                # pL -> L[i*dim + i + 1]
        leaq    8(%r13,%rax,8), %r10     # pX -> X[i + 1, j]

        # ---- s = dot( L[i*dim + i + 1 .. i*dim + dim - 1],
        #                 X[i + 1 .. dim - 1, j] ) ----
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm8, %xmm8, %xmm8      # scalar tail accumulator

        testq   %rcx, %rcx
        jz      .Lreduce

        cmpq    $16, %rcx
        jb      .Lrest4
        movq    %rcx, %r9
        shrq    $4, %r9                  # number of 16-element blocks
        andq    $15, %rcx                # remaining elements

        .p2align 4
.Lblk16:
        vmovupd 0(%r10),  %ymm4
        vmovupd 32(%r10), %ymm5
        vmovupd 64(%r10), %ymm6
        vmovupd 96(%r10), %ymm7
        vmulpd  0(%r8),   %ymm4, %ymm4
        vmulpd  32(%r8),  %ymm5, %ymm5
        vmulpd  64(%r8),  %ymm6, %ymm6
        vmulpd  96(%r8),  %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %r8
        addq    $128, %r10
        decq    %r9
        jnz     .Lblk16

        .p2align 4
.Lrest4:
        cmpq    $4, %rcx
        jb      .Lrest1
.L4:
        vmovupd (%r10), %ymm4
        vmulpd  (%r8),  %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r8
        addq    $32, %r10
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .L4

        .p2align 4
.Lrest1:
        testq   %rcx, %rcx
        jz      .Lreduce
.L1:
        vmovsd  (%r10), %xmm4
        vmulsd  (%r8),  %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %r8
        addq    $8, %r10
        decq    %rcx
        jnz     .L1

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0      # s in lane 0

        # ---- X[i,j] = factor * ( X[i,j] + s ) ----
        vaddsd  (%r13,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)

        # next row
        incq    %rax
        addq    %rdx, %r11               # advance the L walker: L[(i+1)*dim + (i+2)]
        cmpq    %r12, %rax
        jb      .Lrow

        # next column
        addq    %rbx, %r13
        decq    %r15
        jnz     .Lcol

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   tri_left_apply, .-tri_left_apply

        .section .note.GNU-stack,"",@progbits
