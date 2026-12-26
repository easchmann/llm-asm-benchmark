# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return -> xmm0
    .text
    .globl dot
    .type  dot, @function
dot:
    # accumulator: xmm0, lanes 0..3 hold partial sums; start at zero
    vxorpd  %xmm0, %xmm0, %xmm0

    xorl    %ecx, %ecx              # i = 0

    # ---- main loop: 4 doubles per iteration, while i+4 <= n ----
.Lloop4:
    leaq    4(%rcx), %rax
    cmpq    %rdi, %rax
    ja      .Lremainder

    vmovupd (%rsi,%rcx,8), %xmm1    # x[i..i+3]
    vmovupd (%rdx,%rcx,8), %xmm2    # y[i..i+3]
    vmulpd  %xmm2, %xmm1, %xmm1     # x[i+k]*y[i+k]
    vaddpd  %xmm1, %xmm0, %xmm0     # accumulate

    addq    $4, %rcx
    jmp     .Lloop4

    # ---- scalar tail for the remaining 0..3 elements ----
.Lremainder:
    cmpq    %rdi, %rcx
    jae     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lremainder

    # ---- horizontal sum of the 4 lanes in xmm0 ----
.Ldone:
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = {hi lane, hi lane}
    vaddpd  %xmm1, %xmm0, %xmm0     # lane0 = s0+s1, lane1 = s2+s3
    vmovhlps %xmm0, %xmm0, %xmm2    # xmm2 low = lane1 (s2+s3)
    vaddsd  %xmm2, %xmm0, %xmm0     # total
    ret

    .size dot, .-dot
