# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64, GNU assembler, AT&T syntax.
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Per row i:
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
#
# Leaf function: no calls, no stack frame, no callee-saved registers touched.
# Uses only SSE2 instructions; unaligned loads since alignment is not guaranteed.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    movapd %xmm0, %xmm6            # xmm6 = alpha (kept across whole call)
    movapd %xmm1, %xmm7            # xmm7 = beta
    xorl   %r10d, %r10d            # i = 0

.Lrow_loop:
    # ---- initialize accumulators for row i ----
    xorpd  %xmm0, %xmm0            # xmm0 = accA  (A row dot x, lanes even j)
    xorpd  %xmm1, %xmm1            # xmm1 = accB  (B row dot x, lanes even j)
    xorpd  %xmm2, %xmm2            # xmm2 = accA2 (second A accumulator)
    xorpd  %xmm3, %xmm3            # xmm3 = accB2 (second B accumulator)
    xorl   %r11d, %r11d            # j = 0
    leaq   -3(%rdi), %rax          # rax = n - 3 (signed; may be < 0)

    # ---- main loop: process 4 columns (2 x 2-double vectors) per iteration ----
.Lunroll4:
    cmpq   %rax, %r11
    jge    .Lpair                  # fewer than 4 columns left
    movupd (%r8,%r11,8), %xmm4     # x[j], x[j+1]
    movupd (%rsi,%r11,8), %xmm5    # A[i][j], A[i][j+1]
    mulpd  %xmm4, %xmm5
    addpd  %xmm5, %xmm0
    movupd (%rdx,%r11,8), %xmm5    # B[i][j], B[i][j+1]
    mulpd  %xmm4, %xmm5
    addpd  %xmm5, %xmm1
    movupd 16(%r8,%r11,8), %xmm4   # x[j+2], x[j+3]
    movupd 16(%rsi,%r11,8), %xmm5  # A[i][j+2], A[i][j+3]
    mulpd  %xmm4, %xmm5
    addpd  %xmm5, %xmm2
    movupd 16(%rdx,%r11,8), %xmm5  # B[i][j+2], B[i][j+3]
    mulpd  %xmm4, %xmm5
    addpd  %xmm5, %xmm3
    addq   $4, %r11
    jmp    .Lunroll4

    # ---- leftover full pairs: 2 columns per iteration ----
.Lpair:
    leaq   1(%r11), %rax           # rax = j + 1
    cmpq   %rax, %rdi
    jbe    .Lscalar                # n <= j+1  ->  no complete pair left
    movupd (%r8,%r11,8), %xmm4     # x[j], x[j+1]
    movupd (%rsi,%r11,8), %xmm5    # A[i][j], A[i][j+1]
    mulpd  %xmm4, %xmm5
    addpd  %xmm5, %xmm0
    movupd (%rdx,%r11,8), %xmm5    # B[i][j], B[i][j+1]
    mulpd  %xmm4, %xmm5
    addpd  %xmm5, %xmm1
    addq   $2, %r11
    jmp    .Lpair

    # ---- final scalar element (0 or 1 iteration) ----
.Lscalar:
    cmpq   %rdi, %r11
    jae    .Lrow_done              # j >= n  ->  row complete
    movsd  (%r8,%r11,8), %xmm4     # x[j]
    mulsd  (%rsi,%r11,8), %xmm4    # A[i][j] * x[j]
    addsd  %xmm4, %xmm0
    movsd  (%r8,%r11,8), %xmm4     # x[j]
    mulsd  (%rdx,%r11,8), %xmm4    # B[i][j] * x[j]
    addsd  %xmm4, %xmm1
    incq   %r11
    jmp    .Lscalar

    # ---- horizontal sums: accA + accA2 -> tA, accB + accB2 -> tB ----
.Lrow_done:
    movhlps %xmm0, %xmm4           # xmm4 low = accA high lane
    addsd   %xmm0, %xmm4           # xmm4 = accA sum of lanes
    movhlps %xmm2, %xmm5
    addsd   %xmm2, %xmm5           # xmm5 = accA2 sum of lanes
    addsd   %xmm5, %xmm4           # xmm4 = tmp value (A[i][:] . x)
    movhlps %xmm1, %xmm5
    addsd   %xmm1, %xmm5           # xmm5 = accB sum of lanes
    movhlps %xmm3, %xmm8
    addsd   %xmm3, %xmm8           # xmm8 = accB2 sum of lanes
    addsd   %xmm8, %xmm5           # xmm5 = B[i][:] . x

    # ---- tmp[i] and y[i] ----
    movsd  %xmm4, (%rcx)           # tmp[i] = A dot x
    mulsd  %xmm6, %xmm4            # alpha * tmp value
    mulsd  %xmm7, %xmm5            # beta * B dot x
    addsd  %xmm4, %xmm5
    movsd  %xmm5, (%r9)            # y[i] = alpha*tmp[i] + beta*(B dot x)

    # ---- advance to next row ----
    leaq   (%rsi,%rdi,8), %rsi     # A row pointer += n
    leaq   (%rdx,%rdi,8), %rdx     # B row pointer += n
    addq   $8, %rcx                # next tmp element
    addq   $8, %r9                 # next y element
    incq   %r10
    cmpq   %r10, %rdi
    ja     .Lrow_loop              # i < n ?
    ret
    .size gesummv, .-gesummv
