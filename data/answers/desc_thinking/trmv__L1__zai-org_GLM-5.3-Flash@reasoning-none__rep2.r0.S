/* call-id: 806133 */
#
# void trmv(long n, const double *L, const double *x, double *y)
#
# For every row i (0 <= i < n):
#     y[i] = sum_{j=0..i} L[i][j] * x[j]
#
# L is an n x n row-major matrix; only the lower triangle (j <= i) is
# meaningful (and is only ever touched by this code).
#
# System V AMD64: n -> rdi, L -> rsi, x -> rdx, y -> rcx
# Uses only AVX (256-bit) and VEX-encoded SSE/AVX scalar instructions.
# Preserves callee-saved rbx and r12; clobbers rax, r8-r11.
#
    .text
    .p2align 4
    .globl trmv
    .type  trmv, @function
trmv:
    push   %rbx                      # save callee-saved registers we use
    push   %r12

    mov    %rsi,  %r8                # r8 = byte pointer to current row of L
    mov    %rdi,  %r12
    shl    $3,    %r12               # r12 = 8*n = row stride in bytes
    mov    %rcx,  %rbx               # rbx = running pointer to y[i]
    xor    %r10d, %r10d              # r10 = i (row index)

.Lrow_loop:
    lea    1(%r10), %r11             # r11 = count = i + 1 (number of useful elements)
    vxorpd %ymm0, %ymm0, %ymm0       # vector accumulator (lanes for j,   j+1, j+2, j+3)
    vxorpd %ymm3, %ymm3, %ymm3       # second vector accumulator (independent chain)
    xor    %r9d,  %r9d               # r9 = j (element index within the row)

    # ---- main loop: 8 doubles per iteration --------------------------------
.Lmain8:
    mov    %r11,  %rax
    sub    %r9,   %rax               # rax = count - j
    cmp    $8,    %rax
    jl     .Lmid4                    # fewer than 8 elements left

    vmovupd (%r8,%r9,8),  %ymm1      # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2      # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd 32(%r8,%r9,8),  %ymm1    # L[i][j+4..j+7]
    vmovupd 32(%rdx,%r9,8), %ymm2    # x[j+4..j+7]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    add    $8, %r9
    jmp    .Lmain8

    # ---- middle loop: 4 doubles per iteration ------------------------------
.Lmid4:
    mov    %r11,  %rax
    sub    %r9,   %rax
    cmp    $4,    %rax
    jl     .Ltail

    vmovupd (%r8,%r9,8),  %ymm1      # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2      # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add    $4, %r9
    jmp    .Lmid4

    # ---- scalar loop: 0..3 remaining elements (SSE2 semantics, VEX form) ----
.Ltail:
    vxorpd %xmm4, %xmm4, %xmm4       # scalar accumulator
.Ltail_loop:
    cmp    %r11, %r9                 # j >= count ?
    jge    .Lreduce

    vmovsd  (%r8,%r9,8),  %xmm1      # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm4, %xmm4

    inc    %r9
    jmp    .Ltail_loop

    # ---- horizontal reduction of the accumulators, store y[i] --------------
.Lreduce:
    vaddpd    %ymm3, %ymm0, %ymm0    # fold the two vector accumulators together
    vextractf128 $1, %ymm0, %xmm1    # high pair of lanes  -> {p2, p3}
    vaddpd    %xmm1, %xmm0, %xmm0    # pairwise sums       -> {s0, s1} = {p0+p2, p1+p3}
    vunpckhpd %xmm0, %xmm0, %xmm1    # broadcast high lane -> {s1, s1}
    vaddsd    %xmm1, %xmm0, %xmm0    # s0 + s1
    vaddsd    %xmm4, %xmm0, %xmm0    # fold in the scalar tail accumulator
    vmovsd    %xmm0, (%rbx)          # y[i] = result

    add    %r12, %r8                 # advance to the next row of L
    add    $8,   %rbx                # advance y pointer to y[i+1]
    inc    %r10                      # ++i
    cmp    %rdi, %r10
    jl     .Lrow_loop

    pop    %r12
    pop    %rbx
    ret

    .size trmv, .-trmv
