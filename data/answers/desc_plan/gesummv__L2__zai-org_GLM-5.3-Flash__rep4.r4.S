# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# y = alpha*A*x + beta*B*x, computed per row i as two dot products:
#   y[i] = alpha*sum_j A[i*n+j]*x[j] + beta*sum_j B[i*n+j]*x[j]
#
# SysV integer-class args in order (n, A, B, tmp, x, y) -> rdi, rsi, rdx,
# rcx, r8, r9; SSE-class args (alpha, beta) -> xmm0, xmm1.  No stack args.
# tmp is not needed.  No callee-saved register is touched; epilogue is ret.
#
# Registers:
#   r10 = n (outer bound)          r11 = j (inner index)
#   rdi = n & ~3 (vector loop exclusive bound)
#   rcx = 8*n (row stride; kills tmp)
#   rsi = current A row, rdx = current B row, r8 = x base, r9 = y cursor
#   ymm0 = alpha broadcast, ymm1 = beta broadcast
#   ymm2 = accA (4 partial sums), ymm3 = accB (4 partial sums)
#   ymm4/ymm5/ymm6/ymm7 = scratch (x, row loads / tail accumulators)
#
# CRITICAL VEX RULE (this is what the previous version got wrong):
# any instruction whose destination is an XMM register zeroes bits 255:128
# of the YMM register it lives in.  Therefore the scalar-remainder loop
# must NOT accumulate directly into ymm2/ymm3 (which still hold lanes 1-3
# of the vector partial sums); it uses dedicated scratch accumulators
# instead, and the 4-lane accumulators are only touched with XMM
# destinations after their high 128 bits have been extracted.

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    movq    %rdi, %r10              # r10 = n
    andq    $~3, %rdi               # rdi = n & ~3 : exclusive bound of
                                    # the vectorized inner loop (0 if n<4)
    movq    %r10, %rcx
    shlq    $3, %rcx                # rcx = 8*n, row stride of A and B
    vbroadcastsd %xmm0, %ymm0        # alpha in every lane of ymm0
    vbroadcastsd %xmm1, %ymm1        # beta in every lane of ymm1
    xorl    %eax, %eax              # i = 0 (outer row counter)

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2      # accA = 0
    vxorpd  %ymm3, %ymm3, %ymm3      # accB = 0
    xorl    %r11d, %r11d             # j = 0

    # vectorized inner loop: j .. j+3 while j+4 <= n
.Lvec:
    cmpq    %rdi, %r11
    jae     .Lvec_done

    vmovupd (%rsi,%r11,8), %ymm4     # row of A, elements j..j+3
    vmovupd (%r8,%r11,8),  %ymm5     # x[j..j+3]
    vfmadd231pd %ymm5, %ymm4, %ymm2  # accA += A*x
    vmovupd (%rdx,%r11,8), %ymm6     # row of B, elements j..j+3
    vfmadd231pd %ymm5, %ymm6, %ymm3  # accB += B*x (x load reused)

    addq    $4, %r11
    jmp     .Lvec

.Lvec_done:
    # scalar remainder (0..3 elements).  Accumulate into fresh scratch
    # accumulators ymm6/ymm7: all XMM-destination writes below may clobber
    # the upper halves of ymm4/ymm5 (dead) and zero ymm6/ymm7's upper
    # halves (don't care), but ymm2/ymm3 stay untouched.
    vxorpd  %ymm6, %ymm6, %ymm6      # tail accA (lane 0 only)
    vxorpd  %ymm7, %ymm7, %ymm7      # tail accB (lane 0 only)
.Lrem:
    cmpq    %r10, %r11
    jae     .Lrem_done

    vmovsd  (%rsi,%r11,8), %xmm5     # A[i*n+j]   (kills ymm5 upper: dead)
    vmovsd  (%r8,%r11,8),  %xmm4     # x[j]       (kills ymm4 upper: dead)
    vfmadd231sd %xmm4, %xmm5, %xmm6  # tail accA += A*x
    vmovsd  (%rdx,%r11,8), %xmm5     # B[i*n+j]
    vfmadd231sd %xmm4, %xmm5, %xmm7  # tail accB += B*x

    incq    %r11
    jmp     .Lrem

.Lrem_done:
    # horizontal reduce accA: sum = (p0+p2) + (p1+p3)
    vextractf128 $1, %ymm2, %xmm4    # xmm4 = (p2, p3); ymm2 still intact
    vaddpd  %xmm4, %xmm2, %xmm2      # (p0+p2, p1+p3); upper now expendable
    vunpckhpd %xmm2, %xmm2, %xmm4    # xmm4 low = p1+p3
    vaddsd  %xmm4, %xmm2, %xmm2      # full dot product (vector part)
    vaddsd  %xmm6, %xmm2, %xmm2      # plus scalar-remainder part
    # horizontal reduce accB
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3

    # y[i] = alpha*dotA + beta*dotB  (xmm0 low lane still = alpha)
    vmulsd  %xmm3, %xmm1, %xmm5      # beta * dotB
    vfmadd231sd %xmm0, %xmm2, %xmm5  # + alpha * dotA (single rounding)
    vmovsd  %xmm5, (%r9)             # store y[i]

    addq    %rcx, %rsi               # A row pointer += 8*n bytes
    addq    %rcx, %rdx               # B row pointer += 8*n bytes
    addq    $8, %r9                  # y += 1 element
    incq    %rax                     # i++
    cmpq    %r10, %rax
    jb      .Louter

    ret
    .size   gesummv, .-gesummv
