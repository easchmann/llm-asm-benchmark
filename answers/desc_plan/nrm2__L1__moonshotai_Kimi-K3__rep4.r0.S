    .text
    .globl  nrm2
    .type   nrm2, @function
# double nrm2(long n, const double *x)
#   rdi = n  (n >= 1)
#   rsi = x  (pointer to n doubles)
#   returns sqrt(sum x[i]*x[i]) in xmm0
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 4-lane accumulator, all zero

    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = q = n / 4  (n positive, shr is fine)
    movq    %rdi, %rdx
    andq    $3, %rdx                # rdx = r = n % 4

    testq   %rcx, %rcx
    je      .Lreduce                # q == 0: skip vector loop (accumulator is 0)

    .p2align 4
.Lloop4:                            # main loop: 4 doubles per iteration
    vmovupd (%rsi), %ymm1           # load x[i..i+3] (unaligned-safe)
    vmulpd  %ymm1, %ymm1, %ymm1     # square all 4 lanes
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $32, %rsi               # advance pointer by 4 doubles
    decq    %rcx
    jne     .Lloop4

.Lreduce:                           # horizontal sum of ymm0 -> xmm0 (low)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = (p2, p3)
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = (p0+p2, p1+p3)
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 low = p1+p3
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 low = p0+p1+p2+p3

    testq   %rdx, %rdx
    je      .Ldone                  # r == 0: no leftover elements
    .p2align 4
.Ltail:                             # scalar tail: 1 double per iteration
    vmovsd  (%rsi), %xmm1           # load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1     # square it
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    addq    $8, %rsi                # advance pointer by 1 double
    decq    %rdx
    jne     .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0     # hardware sqrt, result in xmm0
    vzeroupper                      # avoid AVX/SSE transition penalty for caller
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
