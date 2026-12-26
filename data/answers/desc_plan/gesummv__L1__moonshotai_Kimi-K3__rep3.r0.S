# gesummv: for each row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j]*x[j])
#
# SysV ABI args:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Register use:
#   rdi = n (constant)        r11 = 8*n (row stride / row byte length)
#   rbx = 8*(n & ~7)          r12 = 8*(n & ~3)
#   rsi/rdx = running A/B row pointers (advanced by r11 per row)
#   rcx/r9  = running tmp/y pointers (advanced by 8 per row)
#   rax = i                   r10 = j byte offset within a row
#   xmm0 = alpha, xmm1 = beta (never written)
#   ymm2/ymm3 = A accumulators, ymm4/ymm5 = B accumulators
#   ymm6..ymm11 = load/multiply scratch, xmm12..xmm14 = reduce/scale scratch

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %r11
    shlq    $3, %r11                # r11 = 8*n
    movq    %rdi, %rbx
    andq    $-8, %rbx
    shlq    $3, %rbx                # rbx = 8*(n & ~7): end of 8-wide loop
    movq    %rdi, %r12
    andq    $-4, %r12
    shlq    $3, %r12                # r12 = 8*(n & ~3): end of 4-wide step
    xorl    %eax, %eax              # i = 0

.Lrow:
    # zero the four accumulators (not vzeroall: xmm0/xmm1 must survive)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xorl    %r10d, %r10d            # j byte offset = 0

    # ---- main loop: 8 columns per iteration ----
    cmpq    %rbx, %r10
    jae     .Lmain8_done
.Lmain8:
    vmovupd (%r8,%r10),   %ymm6     # x[j..j+3]
    vmovupd 32(%r8,%r10), %ymm7     # x[j+4..j+7]
    vmulpd  (%rsi,%r10),   %ymm6, %ymm8
    vaddpd  %ymm8,  %ymm2, %ymm2    # accA0 += A[j..j+3]     * x[j..j+3]
    vmulpd  32(%rsi,%r10), %ymm7, %ymm9
    vaddpd  %ymm9,  %ymm3, %ymm3    # accA1 += A[j+4..j+7]   * x[j+4..j+7]
    vmulpd  (%rdx,%r10),   %ymm6, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4    # accB0 += B[j..j+3]     * x[j..j+3]
    vmulpd  32(%rdx,%r10), %ymm7, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5    # accB1 += B[j+4..j+7]   * x[j+4..j+7]
    addq    $64, %r10
    cmpq    %rbx, %r10
    jb      .Lmain8
.Lmain8_done:

    # ---- one guarded 4-column step ----
    cmpq    %r12, %r10
    jae     .Lreduce
    vmovupd (%r8,%r10), %ymm6
    vmulpd  (%rsi,%r10), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%r10), %ymm6, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    addq    $32, %r10

    # ---- horizontal reductions (unpckhpd only: SSE2 shuffles) ----
.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2     # fold the two A accumulators
    vextractf128 $1, %ymm2, %xmm12
    vaddpd  %xmm12, %xmm2, %xmm2    # 2 partial sums
    vunpckhpd %xmm2, %xmm2, %xmm12
    vaddsd  %xmm12, %xmm2, %xmm2    # scalar sumA in low 64 of xmm2

    vaddpd  %ymm5, %ymm4, %ymm4     # fold the two B accumulators
    vextractf128 $1, %ymm4, %xmm13
    vaddpd  %xmm13, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm13
    vaddsd  %xmm13, %xmm4, %xmm4    # scalar sumB in low 64 of xmm4

    # ---- scalar tail: n mod 4 iterations ----
    cmpq    %r11, %r10
    jae     .Ltail_done
.Ltail:
    vmovsd  (%r8,%r10), %xmm6       # x[j]
    vmulsd  (%rsi,%r10), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2     # sumA += A[i][j]*x[j]
    vmulsd  (%rdx,%r10), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4     # sumB += B[i][j]*x[j]
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Ltail
.Ltail_done:

    # ---- row stores: tmp[i] = sumA; y[i] = alpha*sumA + beta*sumB ----
    vmovsd  %xmm2, (%rcx)
    vmulsd  %xmm2, %xmm0, %xmm13    # alpha * sumA
    vmulsd  %xmm4, %xmm1, %xmm14    # beta  * sumB
    vaddsd  %xmm14, %xmm13, %xmm13
    vmovsd  %xmm13, (%r9)

    # ---- advance to next row ----
    addq    %r11, %rsi
    addq    %r11, %rdx
    addq    $8, %rcx
    addq    $8, %r9
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
