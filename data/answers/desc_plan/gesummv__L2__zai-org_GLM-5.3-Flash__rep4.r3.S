# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha*A*x + beta*B*x elementwise:
#   for i in 0..n-1:
#       y[i] = alpha * sum_j A[i*n+j]*x[j] + beta * sum_j B[i*n+j]*x[j]
#
# IMPORTANT (SysV register assignment is BY CLASS, not by position):
#   The integer-class arguments n, A, B, tmp, x, y are assigned, in order
#   of appearance, to rdi, rsi, rdx, rcx, r8, r9.
#   The SSE-class arguments alpha, beta are assigned, in order, to xmm0, xmm1.
#   So the actual mapping on entry is:
#       rdi = n     rsi = A     rdx = B     rcx = tmp   r8 = x     r9 = y
#       xmm0 = alpha    xmm1 = beta
#   There are NO stack arguments (8 args fit in registers by class).
#
# tmp is not used. No callee-saved register is touched; epilogue is `ret`.
# Only AVX1 instructions are used (plus SSE2-equivalent scalar AVX forms),
# so no FMA3/AVX2 dependency.
#
# Internal registers:
#   r10 = n                     (outer loop + remainder bound)
#   rdi = n & ~3                (vectorized inner loop exclusive bound)
#   rcx = 8*n                   (row stride in bytes; kills tmp)
#   rax = i                     (outer counter)
#   r11 = j                     (inner counter)
#   rsi = current row of A      (advanced by stride each i)
#   rdx = current row of B      (advanced by stride each i)
#   r8  = x base pointer        (constant)
#   r9  = y pointer             (advanced by 8 each i)
#   ymm2 = accA, ymm3 = accB (4 partial sums each)
#   ymm4 = A row load, ymm5 = x load, ymm6 = B row load, ymm7 = product scratch
#   xmm0/xmm1 low lane = alpha/beta, used in the scalar epilogue

    .text
    .globl gesummv
    .type   gesummv, @function

gesummv:
    movq    %rdi, %r10              # r10 = n
    andq    $~3, %rdi               # rdi = n & ~3, exclusive bound of vector loop
                                    # (0 when n < 4 -> vector loop skipped)
    movq    %r10, %rcx
    shlq    $3, %rcx                # rcx = 8*n, row stride of A and B in bytes
    # rsi, rdx already point to rows 0 of A and B; r8 = x; r9 = y
    xorl    %eax, %eax              # i = 0

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # accB = 0
    xorl    %r11d, %r11d            # j = 0

    # vectorized inner loop: processes j..j+3 while j+4 <= n
.Lvec:
    cmpq    %rdi, %r11
    jae     .Lvec_done

    vmovupd (%rsi,%r11,8), %ymm4        # A[i*n+j .. j+3]
    vmovupd (%r8,%r11,8),  %ymm5        # x[j .. j+3]
    vmulpd  %ymm5, %ymm4, %ymm7         # A*x
    vaddpd  %ymm7, %ymm2, %ymm2         # accA += A*x
    vmovupd (%rdx,%r11,8), %ymm6        # B[i*n+j .. j+3]
    vmulpd  %ymm5, %ymm6, %ymm7         # B*x (x load reused)
    vaddpd  %ymm7, %ymm3, %ymm3         # accB += B*x

    addq    $4, %r11
    jmp     .Lvec

.Lvec_done:
    # scalar remainder: j in [n & ~3, n), at most 3 iterations
.Lrem:
    cmpq    %r10, %r11
    jae     .Lrem_done

    vmovsd  (%rsi,%r11,8), %xmm4        # A[i*n+j]
    vmovsd  (%r8,%r11,8),  %xmm5        # x[j]
    vmulsd  %xmm5, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2         # accA lane 0 (upper lanes preserved)
    vmovsd  (%rdx,%r11,8), %xmm6        # B[i*n+j]
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3         # accB lane 0

    incq    %r11
    jmp     .Lrem

.Lrem_done:
    # horizontal reduction of accA (4 lanes -> xmm2 low lane)
    vextractf128 $1, %ymm2, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2         # lanes: (p0+p2, p1+p3)
    vunpckhpd %xmm2, %xmm2, %xmm7       # high lane into low position
    vaddsd  %xmm7, %xmm2, %xmm2         # full dotA
    # horizontal reduction of accB (4 lanes -> xmm3 low lane)
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3         # full dotB

    # y[i] = alpha*dotA + beta*dotB (xmm0 low lane = alpha, xmm1 low = beta)
    vmulsd  %xmm3, %xmm1, %xmm5         # beta * dotB
    vmulsd  %xmm2, %xmm0, %xmm4         # alpha * dotA
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9)                # store y[i]

    addq    %rcx, %rsi                  # A row pointer += 8*n
    addq    %rcx, %rdx                  # B row pointer += 8*n
    addq    $8, %r9                     # y pointer += 8
    incq    %rax                        # i++
    cmpq    %r10, %rax
    jb      .Louter

    ret
    .size   gesummv, .-gesummv
