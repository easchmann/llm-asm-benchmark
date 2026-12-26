# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha * A x + beta * B x.
# For each row i, this computes the dot products of row i of A and row i of B
# with x, then forms y[i] = alpha * dotA + beta * dotB.
#
# Register usage (System V AMD64):
#   rdi = n          (kept)
#   xmm0 = alpha     (copied to xmm5)
#   xmm1 = beta      (copied to xmm6)
#   rsi = A          (points at current row of A)
#   rdx = B          (points at current row of B)
#   rcx = tmp        (not needed, reused as loop index)
#   r8  = x
#   r9  = y          (points at current output element)
#   r10 = 8*n (row stride in bytes)
#   r11 = rows remaining
#   rax = scratch / vector-loop limit
#
# Vector loop processes 4 doubles per iteration using AVX (ymm0..ymm4);
# the tail (n % 4 elements) is handled with scalar SSE/AVX ops.
# No AVX-512, no FMA, no function calls. All arrays are accessed with
# unaligned-capable loads (vmovupd / vmovsd).

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    vmovapd %xmm0, %xmm5            # xmm5 = alpha
    vmovapd %xmm1, %xmm6            # xmm6 = beta
    mov    %rdi, %r10
    shl    $3, %r10                 # r10 = 8*n = row stride in bytes
    mov    %rdi, %r11               # r11 = row counter

.Louter:
    # ---- vectorized dot products: 4 lanes at a time ----
    vxorpd %ymm3, %ymm3, %ymm3      # accA (vector, 4 lanes)
    vxorpd %ymm4, %ymm4, %ymm4      # accB (vector, 4 lanes)
    xor    %ecx, %ecx               # j = 0
    cmp    $4, %rdi
    jb     .Lvecdone                # n < 4: skip vector part entirely
    mov    %rdi, %rax
    sub    $3, %rax                 # last valid 4-wide start index + 1
.Lvecloop:
    cmp    %rax, %rcx
    jae    .Lvecdone
    vmovupd (%r8,%rcx,8), %ymm0     # x[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm2    # B[i][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm3, %ymm3      # accA += Arow * x
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4      # accB += Brow * x
    add    $4, %rcx
    jmp    .Lvecloop
.Lvecdone:

    # ---- horizontal reduction of accA (ymm3 -> xmm0) ----
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm3, %xmm1, %xmm1     # [a0+a2, a1+a3]
    vunpckhpd %xmm1, %xmm1, %xmm2   # broadcast a1+a3
    vaddsd  %xmm2, %xmm1, %xmm0     # accA = (a0+a2) + (a1+a3)

    # ---- horizontal reduction of accB (ymm4 -> xmm7) ----
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm7     # accB

    # ---- scalar tail: elements j = n & ~3 .. n-1 ----
.Lscaloop:
    cmp    %rdi, %rcx
    jae    .Lscaldone
    vmovsd (%r8,%rcx,8), %xmm1      # x[j]
    vmovsd (%rsi,%rcx,8), %xmm2     # A[i][j]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0      # accA += A[i][j] * x[j]
    vmovsd (%rdx,%rcx,8), %xmm2     # B[i][j]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm7, %xmm7      # accB += B[i][j] * x[j]
    inc    %rcx
    jmp    .Lscaloop
.Lscaldone:

    # ---- y[i] = alpha * accA + beta * accB ----
    vmulsd %xmm5, %xmm0, %xmm0      # alpha * accA
    vmulsd %xmm6, %xmm7, %xmm7      # beta  * accB
    vaddsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)             # y[i] = result

    # ---- advance row pointers / output pointer ----
    add    $8, %r9
    add    %r10, %rsi               # next row of A
    add    %r10, %rdx               # next row of B
    dec    %r11
    jnz    .Louter

    ret
    .size gesummv, .-gesummv
