    .text
    .globl  nrm2
    .type   nrm2, @function
# double nrm2(long n, const double *x)
#   rdi = n, rsi = x, result in xmm0
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax

    cmpq    $16, %rdi
    jl      .Lv4
    movq    %rdi, %rdx
    andq    $-16, %rdx
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rdx, %rax
    jl      .Lloop16

.Lv4:
    movq    %rdi, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jge     .Lreduce
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lloop4

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %rdi, %rax
    jge     .Lcheck
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lcheck:
    vzeroupper
    vucomisd %xmm0, %xmm0
    jp      .Lsqrt                      # NaN: propagate
    vucomisd .Linf(%rip), %xmm0
    jae     .Lslow                      # overflow
    vucomisd .Ltiny(%rip), %xmm0
    jb      .Lslow                      # possible underflow
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

# Robust scaled path: m = max|x|, result = m * sqrt(sum (x/m)^2)
.Lslow:
    vmovsd  .Labsmask(%rip), %xmm5
    vxorpd  %xmm2, %xmm2, %xmm2         # max
    xorq    %rax, %rax
.Lmaxloop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vandpd  %xmm5, %xmm1, %xmm1
    vmaxsd  %xmm2, %xmm1, %xmm2
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lmaxloop

    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2
    je      .Lretmax                    # all zeros
    vucomisd .Linf(%rip), %xmm2
    jae     .Lretmax                    # contains inf

    xorq    %rax, %rax
.Lscaleloop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vdivsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscaleloop
    vsqrtsd %xmm3, %xmm3, %xmm3
    vmulsd  %xmm2, %xmm3, %xmm0
    ret

.Lretmax:
    vmovapd %xmm2, %xmm0
    ret
    .size   nrm2, .-nrm2

    .section .rodata
    .align  8
.Linf:
    .quad   0x7FF0000000000000
.Ltiny:
    .quad   0x07B0000000000000          # 2^-900
.Labsmask:
    .quad   0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
