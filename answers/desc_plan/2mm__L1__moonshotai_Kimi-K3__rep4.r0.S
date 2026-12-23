```asm
# mm2: void mm2(long ni, long nj, long nk, long nl,
#               double alpha, double beta,
#               double *tmp, const double *A, const double *B,
#               const double *C, double *D)
#
# System V argument mapping at entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   r8 = tmp, r9 = A
#   xmm0 = alpha, xmm1 = beta
#   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D   (rsp points at return address)
#
# Strategy (row-wise broadcast/accumulate, all rays row-major, j-contiguous):
#   Kernel 1 per row i: zero tmp[i][*], then for each k broadcast alpha*A[i][k]
#                       and run tmp[i][j] += factor * B[k][j] over j blocks.
#   Kernel 2 per row i: scale D[i][*] *= beta, then for each k broadcast
#                       tmp[i][k] and run D[i][j] += factor * C[k][j] over j.
# Each column sweep = 32-byte AVX loop + optional 16-byte step + optional
# 8-byte step, byte counts derived from the runtime sizes (sizes >= 1).

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    # Fetch stack arguments BEFORE pushing anything.
    movq    8(%rsp), %r10           # r10 = B
    movq    16(%rsp), %r11          # r11 = C
    movq    24(%rsp), %rax          # rax = D

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rcx                    # [rsp+16] = nl (saved for kernel 2)
    pushq   %r11                    # [rsp+8]  = C  (saved for kernel 2)
    pushq   %rax                    # [rsp]    = D  (saved for kernel 2)

# ======================= Kernel 1: tmp = alpha * A * B =======================
    leaq    (,%rsi,8), %rcx         # rcx = nj*8       (tmp/B row size in bytes)
    leaq    -32(%rcx), %r11         # r11 = nj*8 - 32  (full-vector bound)
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = 0.0 constant

    xorq    %rbx, %rbx              # rbx = i = 0
    movq    %r8, %rbp               # rbp = &tmp[i][0]
    movq    %r9, %r12               # r12 = &A[i][0]
.Lk1_i:
    cmpq    %rdi, %rbx
    jge     .Lk1_done

    # ---- zero tmp[i][0..nj-1] ----
    xorq    %r十五d, %r15d, %r15    # (see note: use plain form)
    xorq    %r15, %r15              # r15 = joff = 0
