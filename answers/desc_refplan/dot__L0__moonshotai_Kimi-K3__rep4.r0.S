    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y, result in xmm0
dot:
    vxorpd  %ymm0, %ymm0, %ymm0          # accumulator: four partial sums = 0.0
    movq    %rdi, %rax
    andq    $-4, %rax                    # rax = n rounded down to a multiple of 4
    xorl    %ecx, %ecx                   # i = 0

    # ---- vector loop: four elements per iteration ----
    cmpq    %rax, %rcx
    jae     .Lreduce                     # skip when n < 4
.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1         # load x[i..i+3] (unaligned ok)
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec

.Lreduce:
    # ---- reduce the four lanes of ymm0 into the low lane of xmm0 ----
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = {lane2, lane3}
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0 = {l0+l2, l1+l3}
    vunpckhpd %xmm0, %xmm0, %xmm1        # xmm1 low lane = l1+l3
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0 low lane = total so far

    # ---- scalar tail: remaining n mod 4 elements ----
    cmpq    %rdi, %rcx
    jge     .Ldone
.Ltail:
    vmovsd  (%rsi,%rcx,8), %xmm1         # load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1  # xmm1 = x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltail

.Ldone:
    vzeroupper                           # clear upper ymm state (xmm0 kept)
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
