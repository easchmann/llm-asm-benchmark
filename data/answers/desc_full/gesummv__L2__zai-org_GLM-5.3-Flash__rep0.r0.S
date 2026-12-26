# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# computes: y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
#
# SysV x86-64:
#   rdi = n      xmm0 = alpha   rsi = A
#   xmm1 = beta  rdx = B        rcx = tmp (unused, treated as scratch/free)
#   r8  = x      r9  = y
#
# Strategy: for each row i, compute both dot products (rowA . x) and (rowB . x)
# with an AVX 4-wide vector loop plus a scalar tail, then combine:
#   y[i] = alpha * dotA + beta * dotB
#
# No AVX-512, no FMA, no function calls.

    .text
    .globl gesummv
    .type  gesummv, @function
    .p2align 4
gesummv:
    # Stable copies of alpha / beta (VEX-encoded, so ymm12/13 are fine)
    vmovapd   %xmm0, %xmm12            # xmm12 = alpha
    vmovapd   %xmm1, %xmm13            # xmm13 = beta

    # Vector main-loop limit: n rounded down to a multiple of 4
    mov       %rdi, %rax
    and       $-4, %rax                # rax = n - (n % 4)

    mov       %rdi, %r11               # outer loop counter = n (rows)

.Lrow_loop:
    vxorpd    %ymm2, %ymm2, %ymm2      # ymm2 = accA (4-wide partial sums, A row)
    vxorpd    %ymm3, %ymm3, %ymm3      # ymm3 = accB (4-wide partial sums, B row)
    vxorpd    %xmm14, %xmm14, %xmm14   # xmm14 = scalar tail accumulator (A)
    vxorpd    %xmm15, %xmm15, %xmm15   # xmm15 = scalar tail accumulator (B)
    xor       %r10d, %r10d             # r10 = j = 0

.Lvec_loop:
    cmp       %rax, %r10
    jae       .Ltail_loop              # j >= n_vector -> scalar tail
    vmovupd   (%rsi,%r10,8), %ymm0     # A[i][j .. j+3]
    vmovupd   (%r8,%r10,8),  %ymm4     # x[j .. j+3]
    vmulpd    %ymm4, %ymm0, %ymm0
    vaddpd    %ymm0, %ymm2, %ymm2      # accA += Arow * x
    vmovupd   (%rdx,%r10,8), %ymm1     # B[i][j .. j+3]
    vmulpd    %ymm4, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm3, %ymm3      # accB += Brow * x
    add       $4, %r10
    jmp       .Lvec_loop

.Ltail_loop:
    cmp       %rdi, %r10
    jae       .Lhadd                   # j >= n -> done with this row
    vmovsd    (%rsi,%r10,8), %xmm0     # A[i][j]
    vmulsd    (%r8,%r10,8),  %xmm0, %xmm0
    vaddsd    %xmm0, %xmm14, %xmm14    # dotA_tail += A[i][j]*x[j]
    vmovsd    (%rdx,%r10,8), %xmm0     # B[i][j]
    vmulsd    (%r8,%r10,8),  %xmm0, %xmm0
    vaddsd    %xmm0, %xmm15, %xmm15    # dotB_tail += B[i][j]*x[j]
    inc       %r10
    jmp       .Ltail_loop

.Lhadd:
    # Horizontal sum of accA: ymm2 -> scalar
    vextractf128 $1, %ymm2, %xmm0       # xmm0 = {a2, a3}
    vaddpd    %xmm2, %xmm0, %xmm0       # xmm0 = {a0+a2, a1+a3}
    vhaddpd   %xmm0, %xmm0, %xmm0       # xmm0[0] = (a0+a2)+(a1+a3)
    vaddsd    %xmm14, %xmm0, %xmm0      # add scalar tail (A)

    # Horizontal sum of accB: ymm3 -> scalar
    vextractf128 $1, %ymm3, %xmm1       # xmm1 = {b2, b3}
    vaddpd    %xmm3, %xmm1, %xmm1       # xmm1 = {b0+b2, b1+b3}
    vhaddpd   %xmm1, %xmm1, %xmm1       # xmm1[0] = (b0+b2)+(b1+b3)
    vaddsd    %xmm15, %xmm1, %xmm1      # add scalar tail (B)

    # y[i] = alpha*dotA + beta*dotB
    vmulsd    %xmm12, %xmm0, %xmm0
    vmulsd    %xmm13, %xmm1, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    vmovsd    %xmm0, (%r9)
    add       $8, %r9

    # Advance row pointers: A += n, B += n (elements)
    lea       (%rsi,%rdi,8), %rsi
    lea       (%rdx,%rdi,8), %rdx

    dec       %r11
    jnz       .Lrow_loop
    ret

    .size gesummv, .-gesummv
