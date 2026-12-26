# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# y = alpha * A x + beta * B x   (A, B row-major n x n)
#
# GNU assembler, AT&T syntax, System V, AVX only (no AVX-512).

    .text
    .globl gesummv
    .type  gesummv, @function

# Incoming (System V):
#   n     -> %rdi
#   alpha -> %xmm0
#   beta  -> %xmm1
#   A     -> %rsi
#   B     -> %rdx
#   tmp   -> %rcx
#   x     -> %r8
#   y     -> %r9
#
# Register assignment:
#   %rdi : rows remaining (outer loop counter, n -> 0)
#   %rsi : current row of A (advance by 8n each row)
#   %rdx : current row of B (advance by 8n each row)
#   %rcx : current tmp[i] (advance by 8 each row)
#   %r8  : x (constant)
#   %r9  : current y[i] (advance by 8 each row)
#   %rax : 8 * (n & -4)  byte limit for the vectorized part of a row
#   %r10 : 8n  (row stride in bytes / end-of-row byte offset)
#   %r11 : column byte offset within the current row
#   %ymm2 / %ymm3 : accumulators for A x and B x partial sums
#   %ymm4 / %xmm5, %xmm6 : temporaries (%xmm0, %xmm1 kept intact)
#
# Only caller-saved registers are used, so nothing needs to be saved.

gesummv:
    leaq    (,%rdi,8), %r10         # r10 = 8*n
    movq    %rdi, %rax
    andq    $-4, %rax               # nv = n & -4 (vectorized column count)
    salq    $3, %rax                # rax = 8*nv (byte limit for vector part)

.Lrow_loop:
    vpxor   %xmm2, %xmm2, %xmm2     # accA = 0 (zeroes full ymm2)
    vpxor   %xmm3, %xmm3, %xmm3     # accB = 0 (zeroes full ymm3)
    xorl    %r11d, %r11d            # column byte offset j = 0

    # Vectorized part: j in [0, 8*nv), step 32 (4 doubles)
.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done
    vmovupd (%r8,%r11), %ymm4       # x[j .. j+3]
    vmulpd  (%rsi,%r11), %ymm4, %ymm5   # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11), %ymm4, %ymm5   # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $32, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce accA: ymm -> xmm (sum of halves), then sum the two lanes
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2     # lane0 += lane2, lane1 += lane3
    vunpckhpd %xmm2, %xmm2, %xmm5   # xmm5 = high lane of xmm2
    vaddsd  %xmm5, %xmm2, %xmm2     # accA (scalar in xmm2)

    # Reduce accB the same way
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3     # accB (scalar in xmm3)

    # Scalar tail: columns j in [nv, n); offsets in [8*nv, 8*n), step 8
    movq    %rax, %r11
.Lscal_loop:
    cmpq    %r10, %r11
    jae     .Lscal_done
    vmovsd  (%rsi,%r11), %xmm5      # A[i][j]
    vmulsd  (%r8,%r11), %xmm5, %xmm5    # * x[j]
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rdx,%r11), %xmm5      # B[i][j]
    vmulsd  (%r8,%r11), %xmm5, %xmm5    # * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $8, %r11
    jmp     .Lscal_loop

.Lscal_done:
    # Store tmp[i] = (A x)[i]
    vmovsd  %xmm2, (%rcx)

    # y[i] = alpha * accA + beta * accB
    vmulsd  %xmm2, %xmm0, %xmm5     # alpha * accA
    vmulsd  %xmm3, %xmm1, %xmm6     # beta * accB
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9)

    # Advance row pointers / element pointers
    addq    %r10, %rsi              # next row of A
    addq    %r10, %rdx              # next row of B
    addq    $8, %rcx                # next tmp element
    addq    $8, %r9                 # next y element

    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size gesummv, . - gesummv
