.text
.globl nrm2
.p2align 4, 0x90
.type nrm2, @function

# double nrm2(long n, const double *x)
#
# Strategy:
#   1) Compute tmax = max_i |x[i]|   (vectorized, SSE2)
#   2) If tmax == 0, return 0.0
#   3) Compute tbar = sum_i (x[i]/tmax)^2 using SSE2 and a scalar tail
#   4) Return tmax * sqrt(tbar)
#
# This is overflow/underflow resistant and accurate.
#
# Register discipline (System V AMD64):
#   rdi = n            (long, n>=1)
#   rsi = x            (const double *)
#   Return value in xmm0.

nrm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              # rbx = n
    movq    %rsi, %r12              # r12 = x

    # Compute nfull = n & ~7, nrem = n - nfull
    movq    %rbx, %r13
    andq    $-8, %r13               # r13 = nfull (multiple of 8)
    movq    %rbx, %r14
    subq    %r13, %r14              # r14 = nrem (0..7)

    # -------- pass 1: tmax = max |x[i]| --------

    # Save r13 * 8 in r15 once for pointer arithmetic
    movq    %r13, %r15
    leaq    (%r12, %r15, 8), %r15   # r15 = x + nfull*8 = tail pointer

    # If nfull == 0, skip vector part.
    testq   %r13, %r13
    jz      .Lnrm2_tail_only_max

    # 4 accumulators
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3

    movq    %r12, %rcx              # rcx = running pointer
    movq    %r13, %rdx              # rdx = loop counter (nfull)

.Lnrm2_max_loop:
    movapd  (%rcx),    %xmm4
    movapd  16(%rcx),  %xmm5
    movapd  32(%rcx),  %xmm6
    movapd  48(%rcx),  %xmm7

    andpd   .Lnrm2_signmask(%rip), %xmm4
    andpd   .Lnrm2_signmask(%rip), %xmm5
    andpd   .Lnrm2_signmask(%rip), %xmm6
    andpd   .Lnrm2_signmask(%rip), %xmm7

    maxpd   %xmm4, %xmm0
    maxpd   %xmm5, %xmm1
    maxpd   %xmm6, %xmm2
    maxpd   %xmm7, %xmm3

    addq    $64, %rcx
    subq    $8, %rdx
    jnz     .Lnrm2_max_loop

    # reduce
    maxpd   %xmm1, %xmm0
    maxpd   %xmm2, %xmm0
    maxpd   %xmm3, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # xmm1 = [hi,hi] -> use xmm0 below
    maxsd   %xmm1, %xmm0            # xmm0 = tmax (lane 0)
    jmp     .Lnrm2_max_tail

.Lnrm2_tail_only_max:
    pxor    %xmm0, %xmm0            # tmax = 0.0

.Lnrm2_max_tail:
    # process tail (nrem == 0 or 1..7)
    movq    %r14, %rdx
    testq   %rdx, %rdx
    jz      .Lnrm2_max_done

    movq    %r15, %rcx              # tail pointer
.Lnrm2_max_tail_loop:
    movsd   (%rcx), %xmm1
    andpd   .Lnrm2_signmask(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lnrm2_max_tail_loop

.Lnrm2_max_done:
    # xmm0 = tmax
    pxor    %xmm9, %xmm9
    ucomisd %xmm9, %xmm0
    je      .Lnrm2_zero             # tmax == 0.0

    # Normalize: we will divide each x[i] by tmax.
    # Broadcast tmax into xmm8 as two equal doubles for divpd.
    movapd  %xmm0, %xmm8
    unpcklpd %xmm8, %xmm8            # xmm8 = [tmax, tmax]

    # -------- pass 2: tbar = sum (x[i]/tmax)^2 --------
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3

    testq   %r13, %r13
    jz      .Lnrm2_sum_tail_only

    movq    %r12, %rcx
    movq    %r13, %rdx

.Lnrm2_sum_loop:
    movapd  (%rcx),    %xmm4
    movapd  16(%rcx),  %xmm5
    movapd  32(%rcx),  %xmm6
    movapd  48(%rcx),  %xmm7

    divpd   %xmm8, %xmm4
    divpd   %xmm8, %xmm5
    divpd   %xmm8, %xmm6
    divpd   %xmm8, %xmm7

    mulpd   %xmm4, %xmm4
    mulpd   %xmm5, %xmm5
    mulpd   %xmm6, %xmm6
    mulpd   %xmm7, %xmm7

    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3

    addq    $64, %rcx
    subq    $8, %rdx
    jnz     .Lnrm2_sum_loop

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0

    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0            # xmm0 = tbar for the vector part
    jmp     .Lnrm2_sum_tail

.Lnrm2_sum_tail_only:
    pxor    %xmm0, %xmm0

.Lnrm2_sum_tail:
    movq    %r14, %rdx
    testq   %rdx, %rdx
    jz      .Lnrm2_sum_done

    movq    %r15, %rcx              # tail pointer (already set)
.Lnrm2_sum_tail_loop:
    movsd   (%rcx), %xmm1
    divsd   %xmm8, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lnrm2_sum_tail_loop

.Lnrm2_sum_done:
    # xmm0 = tbar = sum (x[i]/tmax)^2
    sqrtsd  %xmm0, %xmm0            # sqrt(tbar)
    movapd  %xmm0, %xmm1
    mulsd   %xmm8, %xmm0            # tmax * sqrt(tbar)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lnrm2_zero:
    xorl    %eax, %eax
    movq    %rax, %xmm0
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size nrm2, .-nrm2

.section .rodata
.align 16
.Lnrm2_signmask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
