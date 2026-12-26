# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return -> xmm0
    .text
    .globl dot
    .type  dot, @function
dot:
    # accumulator: ymm0, 4 double lanes hold partial sums; start at zero
    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %ecx, %ecx              # i = 0

    # ---- main loop: 4 doubles per iteration, while i+4 <= n ----
.Lloop4:
    leaq    4(%rcx), %rax
    cmpq    %rdi, %rax
    ja      .Lremainder

    vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2    # y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # x[i+k]*y[i+k], k=0..3
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate into 4 lanes

    addq    $4, %rcx
    jmp     .Lloop4

    # ---- scalar tail for the remaining 0..3 elements ----
.Lremainder:
    cmpq    %rdi, %rcx
    jae     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0            # accumulate into lane 0
    incq    %rcx
    jmp     .Lremainder

    # ---- horizontal sum of the 4 lanes in ymm0 ----
.Ldone:
    # first vhaddpd: ymm0 = [l0+l1, l2+l3, l0+l1, l2+l3]
    vhaddpd %ymm0, %ymm0, %ymm0
    # second vhaddpd: low lane = (l2+l3) + (l0+l1) = grand total
    vhaddpd %ymm0, %ymm0, %ymm0
    ret

    .size dot, .-dot
