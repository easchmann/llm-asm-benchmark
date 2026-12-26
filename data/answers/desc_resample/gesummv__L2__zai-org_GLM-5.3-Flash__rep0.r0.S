# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha*A*x + beta*B*x (fused per row: no need for tmp).
#
# System V AMD64 arguments at entry:
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rsi = A
#   %rdx = B
#   %rcx = tmp (unused: rows are fused, but it is fine to ignore)
#   %r8  = x
#   %r9  = y
#
# Register plan:
#   %rsi  running pointer to start of current row of A
#   %rdx  running pointer to start of current row of B
#   %r8   x (constant)
#   %r9   running pointer to y[i]
#   %r10  i (row counter)
#   %r11  byte offset j*8 within the row
#   %rcx  row stride in bytes = n*8 (also the tail loop limit)
#   %rax  vectorized-part limit in bytes = (n & ~3)*8
#   %xmm14 beta, %xmm15 alpha (kept across the loops)
#   %ymm3/%ymm4  4-lane accumulators for sum(A[i][j]*x[j]) and sum(B[i][j]*x[j])
#   %xmm5/%xmm6  scalar accumulators for the 0..3 element tail
#
# Only caller-saved registers are used.

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    # rcx = n * 8 : number of doubles per row * 8, used as row stride
    mov     %rdi, %rcx
    shl     $3, %rcx

    # save alpha and beta in scratch registers
    vmovapd %xmm0, %xmm15           # alpha
    vmovapd %xmm1, %xmm14           # beta

    xor     %r10, %r10              # i = 0

.row_loop:                          # for i = 0 .. n-1
    # limit for the vectorized part: process floor(n/4)*4 columns with AVX
    mov     %rdi, %rax
    and     $-4, %rax
    shl     $3, %rax                # rax = n4 * 8 bytes

    vxorpd  %ymm3, %ymm3, %ymm3     # accA = 0 (4 lanes)
    vxorpd  %ymm4, %ymm4, %ymm4     # accB = 0 (4 lanes)
    vxorpd  %xmm5, %xmm5, %xmm5     # accA_tail = 0 (scalar)
    vxorpd  %xmm6, %xmm6, %xmm6     # accB_tail = 0 (scalar)
    xor     %r11, %r11              # j byte offset = 0

.jvec_loop:                         # main loop: 4 columns at a time
    cmp     %rax, %r11
    jae     .jtail_loop
    vmovupd (%rsi,%r11), %ymm0      # A[i][j .. j+3]
    vmovupd (%rdx,%r11), %ymm1      # B[i][j .. j+3]
    vmovupd (%r8,%r11),  %ymm2      # x[j .. j+3]
    vfmadd231pd %ymm0, %ymm2, %ymm3 # accA += A*x
    vfmadd231pd %ymm1, %ymm2, %ymm4 # accB += B*x
    add     $32, %r11
    jmp     .jvec_loop

.jtail_loop:                        # scalar tail: remaining 0..3 columns
    cmp     %rcx, %r11
    jae     .row_done
    vmovsd  (%rsi,%r11), %xmm0      # A[i][j]
    vmovsd  (%rdx,%r11), %xmm1      # B[i][j]
    vmovsd  (%r8,%r11),  %xmm2      # x[j]
    vfmadd231sd %xmm0, %xmm2, %xmm5 # accA_tail += A[i][j]*x[j]
    vfmadd231sd %xmm1, %xmm2, %xmm6 # accB_tail += B[i][j]*x[j]
    add     $8, %r11
    jmp     .jtail_loop

.row_done:
    # horizontally reduce the 4-lane accumulators to scalars
    vextractf128 $1, %ymm3, %xmm0   # xmm0 = {accA2, accA3}
    vaddpd  %xmm0, %xmm3, %xmm3     # xmm3 = {accA0+accA2, accA1+accA3}
    vunpckhpd %xmm3, %xmm3, %xmm7   # xmm7 = {accA1+accA3, accA1+accA3}
    vaddsd  %xmm7, %xmm3, %xmm0     # xmm0 = sum of all 4 lanes of accA

    vextractf128 $1, %ymm4, %xmm1   # xmm1 = {accB2, accB3}
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm1     # xmm1 = sum of all 4 lanes of accB

    # add in the scalar tail sums
    vaddsd  %xmm5, %xmm0, %xmm0     # sA = sum(A[i][j]*x[j] for all j)
    vaddsd  %xmm6, %xmm1, %xmm1     # sB = sum(B[i][j]*x[j] for all j)

    # y[i] = alpha*sA + beta*sB
    vmulsd  %xmm15, %xmm0, %xmm0    # alpha * sA
    vmulsd  %xmm14, %xmm1, %xmm1    # beta  * sB
    vaddsd  %xmm0, %xmm1, %xmm1     # alpha*sA + beta*sB
    vmovsd  %xmm1, (%r9)            # store y[i]

    # advance row pointers and loop counter
    add     %rcx, %rsi              # A += n
    add     %rcx, %rdx              # B += n
    add     $8, %r9                 # y++
    inc     %r10
    cmp     %rdi, %r10
    jb      .row_loop

    vzeroupper
    ret
    .size   gesummv, .-gesummv
