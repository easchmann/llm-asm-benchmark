    .text
    .globl  nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
#   returns sqrt(sum x[i]^2) in xmm0
nrm2:
    vxorpd  %xmm0, %xmm0, %xmm0        # scalar accumulator
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4

    testq   %rdi, %rdi
    jle     .Ldone                     # n <= 0 -> 0.0

    xorq    %rax, %rax                 # index i

    # ---- main loop: 16 doubles per iteration ----
    movq    %rdi, %rcx
    andq    $-16, %rcx                 # rcx = n rounded down to multiple of 16
    jz      .Lafter16

.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmovupd 64(%rsi,%rax,8), %ymm7
    vmovupd 96(%rsi,%rax,8), %ymm8
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vmulpd  %ymm8, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lafter16:
    # ---- 4 doubles per iteration ----
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Lafter4

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lafter4:
    # ---- combine vector accumulators ----
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1         # 2 lanes
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm0         # scalar total

    # ---- scalar tail ----
    cmpq    %rdi, %rax
    jae     .Ldone
.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
