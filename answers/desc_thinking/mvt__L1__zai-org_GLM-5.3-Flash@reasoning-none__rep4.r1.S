# =============================================================================
# mvt -- matrix-vector products with a matrix and its transpose (PolyBench)
#
#   void mvt(long n, double *x1, double *x2,
#            const double *y_1, const double *y_2, const double *A);
#
#   for i: x1[i] += sum_j A[i][j] * y_1[j]      (row dot products)
#   for i: x2[i] += sum_j A[j][i] * y_2[j]      (column dot products)
#
# A is n x n row-major (A[i][j] = A[i*n + j]); x1/x2 are read-modify-write
# (their incoming values are kept and added to); the arrays do not overlap;
# n >= 1 is a runtime argument.
#
# Strategy: a single pass over the rows of A.  For row j:
#   - x1[j] += dot(row_j(A), y_1)        (4-lane vector loop + scalar tail)
#   - x2[k] += y_2[j] * A[j][k], k = 0 .. n-1   (broadcast multiply-add)
# Summed over all rows j this computes exactly the required two products
# while touching every element of A once with fully linear accesses.
#
# IMPORTANT: for n < 4 the vector part (nv = n & ~3 lanes) is empty; both
# vector loops are therefore guarded so they never run in that case --
# otherwise the 32-byte stores would go past the end of x1/x2/A/y_1.
#
# Target: x86-64 Linux, System V ABI, GNU assembler, AT&T syntax.
# Only SSE2/AVX/AVX2 instructions (no FMA3, no AVX-512); no calls.
#
# Register mapping (System V AMD64):
#   %rdi = n   %rsi = x1   %rdx = x2   %rcx = y_1   %r8 = y_2   %r9 = A
#   scratch: %rax, %r10, %r11 (caller-saved), %r12 (callee-saved, saved here)
# =============================================================================

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        push    %r12

        # nv = n & ~3 : element count covered by the 4-wide vector loops.
        mov     %rdi, %r12
        and     $-4, %r12

        xor     %rax, %rax              # j = 0 (row index)
.Lrow:
        mov     %rax, %r11
        imul    %rdi, %r11              # r11 = j * n (element offset)
        lea     (%r9,%r11,8), %r11      # r11 = &A[j*n]
        vbroadcastsd (%r8,%rax,8), %ymm3 # ymm3 = y_2[j] in every lane

        # ---------------------------------------------------------------
        # x1[j] += (row j of A) . y_1
        # ---------------------------------------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator = 0
        vxorpd  %xmm4, %xmm4, %xmm4     # scalar accumulator for the tail
        xor     %r10, %r10              # element index k = 0

        test    %r12, %r12              # guard: nv == 0 -> skip vector loop
        jz      .Ldot_tail

        .p2align 4
.Ldot_vec:
        vmovupd (%r11,%r10,8), %ymm1          # A[j][k .. k+3]
        vmulpd  (%rcx,%r10,8), %ymm1, %ymm2   # * y_1[k .. k+3]
        vaddpd  %ymm2, %ymm0, %ymm0           # accumulator += product
        add     $4, %r10
        cmp     %r12, %r10
        jl      .Ldot_vec                     # while k < nv

.Ldot_tail:
        cmp     %rdi, %r10
        jge     .Ldot_reduce
        vmovsd  (%r11,%r10,8), %xmm5          # A[j][k]
        vmulsd  (%rcx,%r10,8), %xmm5, %xmm5   # * y_1[k]
        vaddsd  %xmm5, %xmm4, %xmm4
        inc     %r10
        jmp     .Ldot_tail

.Ldot_reduce:
        vextractf128 $1, %ymm0, %xmm1         # upper two lanes
        vaddpd  %xmm1, %xmm0, %xmm0           # [a0+a2, a1+a3]
        vhaddpd %xmm0, %xmm0, %xmm0           # horizontal sum -> one double
        vaddsd  %xmm4, %xmm0, %xmm0           # + scalar tail sum
        vaddsd  (%rsi,%rax,8), %xmm0, %xmm1   # x1[j] + dot product
        vmovsd  %xmm1, (%rsi,%rax,8)

        # ---------------------------------------------------------------
        # x2[k] += y_2[j] * A[j][k]  for k = 0 .. n-1
        # (summed over all rows j this is x2[i] += sum_j A[j][i] * y_2[j])
        # ---------------------------------------------------------------
        xor     %r10, %r10

        test    %r12, %r12              # guard: nv == 0 -> skip vector loop
        jz      .Lupd_tail

        .p2align 4
.Lupd_vec:
        vmovupd (%r11,%r10,8), %ymm1          # A[j][k .. k+3]
        vmulpd  %ymm3, %ymm1, %ymm2           # * y_2[j]
        vaddpd  (%rdx,%r10,8), %ymm2, %ymm2   # + x2[k .. k+3]
        vmovupd %ymm2, (%rdx,%r10,8)
        add     $4, %r10
        cmp     %r12, %r10
        jl      .Lupd_vec                     # while k < nv

.Lupd_tail:
        cmp     %rdi, %r10
        jge     .Lrow_next
        vmulsd  (%r11,%r10,8), %xmm3, %xmm1   # y_2[j] * A[j][k]
        vaddsd  (%rdx,%r10,8), %xmm1, %xmm1   # + x2[k]
        vmovsd  %xmm1, (%rdx,%r10,8)
        inc     %r10
        jmp     .Lupd_tail

.Lrow_next:
        inc     %rax
        cmp     %rdi, %rax
        jl      .Lrow                         # while j < n

        vzeroupper
        pop     %r12
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
