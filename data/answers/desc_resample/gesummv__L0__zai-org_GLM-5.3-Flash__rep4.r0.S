# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B, double *tmp,
#               const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp (unused, may serve as scratch)
#   r8  = x
#   r9  = y
#
# Computes, for every row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]
#
# The inner loop is vectorized with AVX (4 doubles per iteration),
# with a scalar tail for the last (n mod 4) elements. Since A and B
# are contiguous row-major matrices, the row pointers simply advance
# through the whole matrix; only the x pointer is reset per row.

        .text
        .globl  gesummv
        .p2align 4
gesummv:
        # r10 = row counter i (counts down from n)
        # rsi = pointer into A (advances over all n*n elements)
        # rdx = pointer into B (advances over all n*n elements)
        # rax = pointer into x (reset to r8 at each row start)
        # r9  = pointer into y (one result per row)
        mov     r10, rdi
        mov     rax, r8

.Lrow:
        vxorpd  ymm4, ymm4, ymm4        # accA = 0.0 (dot A-row . x)
        vxorpd  ymm5, ymm5, ymm5        # accB = 0.0 (dot B-row . x)

        # vector loop: process 4 elements at a time
        mov     rcx, rdi
        shr     rcx, 2                  # number of full 4-element blocks
        test    rcx, rcx
        jz      .Ltail_prep
.Lvec_loop:
        vmovupd ymm2, [rsi]             # A[i][j..j+3]
        vmulpd  ymm2, ymm2, [rax]       # * x[j..j+3]
        vaddpd  ymm4, ymm4, ymm2        # accA += ...
        vmovupd ymm2, [rdx]             # B[i][j..j+3]
        vmulpd  ymm2, ymm2, [rax]       # * x[j..j+3]
        vaddpd  ymm5, ymm5, ymm2        # accB += ...
        add     rsi, 32
        add     rdx, 32
        add     rax, 32
        dec     rcx
        jnz     .Lvec_loop

.Ltail_prep:
        # scalar tail: remaining (n mod 4) elements
        mov     r11, rdi
        and     r11, 3
        jz      .Lfinish_row
.Ltail:
        vmovsd  xmm2, [rsi]             # A[i][j]
        vmulsd  xmm2, xmm2, [rax]       # * x[j]
        vaddsd  xmm4, xmm4, xmm2        # accA += ...
        vmovsd  xmm2, [rdx]             # B[i][j]
        vmulsd  xmm2, xmm2, [rax]       # * x[j]
        vaddsd  xmm5, xmm5, xmm2        # accB += ...
        add     rsi, 8
        add     rdx, 8
        add     rax, 8
        dec     r11
        jnz     .Ltail

.Lfinish_row:
        # horizontal sum of accA (ymm4) into xmm2[63:0]
        vextractf128 xmm2, ymm4, 1      # [s2, s3]
        vaddpd  xmm2, xmm2, xmm4        # [s0+s2, s1+s3]
        vpermilpd xmm3, xmm2, 1         # swap lanes
        vaddsd  xmm2, xmm2, xmm3        # dotA = total sum
        # horizontal sum of accB (ymm5) into xmm3[63:0]
        vextractf128 xmm3, ymm5, 1
        vaddpd  xmm3, xmm3, xmm5
        vpermilpd xmm4, xmm3, 1
        vaddsd  xmm3, xmm3, xmm4        # dotB = total sum

        # y[i] = alpha * dotA + beta * dotB
        vmulsd  xmm2, xmm2, xmm0        # alpha * dotA
        vmulsd  xmm3, xmm3, xmm1        # beta * dotB
        vaddsd  xmm2, xmm2, xmm3
        vmovsd  [r9], xmm2              # store y[i]
        add     r9, 8

        # next row: rewind the x pointer, continue A/B pointers
        mov     rax, r8
        dec     r10
        jnz     .Lrow

        vzeroupper
        ret
        .type   gesummv, @function
        .size   gesummv, .-gesummv
