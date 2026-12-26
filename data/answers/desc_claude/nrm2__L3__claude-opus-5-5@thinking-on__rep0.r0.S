    .text
    .globl  nrm2
    .type   nrm2, @function
# double nrm2(long n, const double *x)
#   rdi = n, rsi = x, result in xmm0
nrm2:
    # ---------- Pass 1: plain sum of squares ----------
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax
    movq    %rdi, %rdx
    andq    $-16, %rdx
    jz      .Lv4
.L16:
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
    jb      .L16
.Lv4:
    movq    %rdi, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Lred
.L4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .L4
.Lred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ls1:
    cmpq    %rdi, %rax
    jae     .Lcheck
    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .Ls1
.Lcheck:
    vucomisd .Lthresh(%rip), %xmm0
    jp      .Lsqrt              # NaN -> sqrt gives NaN
    jb      .Lscaled            # too small (possible underflow)
    vucomisd .Linf(%rip), %xmm0
    je      .Lscaled            # overflowed
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    # ---------- Scaled path ----------
.Lscaled:
    vbroadcastsd .Labsmask(%rip), %ymm5
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %rdi, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Lmred
.Lm4:
    vmovupd (%rsi,%rax,8), %ymm4
    vandpd  %ymm5, %ymm4, %ymm4
    vmaxpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lm4
.Lmred:
    vextractf128 $1, %ymm0, %xmm1
    vmaxpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
.Lm1:
    cmpq    %rdi, %rax
    jae     .Lmdone
    vmovsd  (%rsi,%rax,8), %xmm4
    vandpd  %xmm5, %xmm4, %xmm4
    vmaxsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .Lm1
.Lmdone:
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je      .Lret               # max == 0 -> return 0
    vucomisd .Linf(%rip), %xmm0
    je      .Lret               # max == inf -> return inf
    vmovsd  %xmm0, %xmm0, %xmm8 # keep max (scalar)
    vbroadcastsd %xmm0, %ymm6   # max in all lanes
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
    cmpq    %rdx, %rax
    jae     .Lsred
.Ls4:
    vmovupd (%rsi,%rax,8), %ymm4
    vdivpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Ls4
.Lsred:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lss1:
    cmpq    %rdi, %rax
    jae     .Lsdone
    vmovsd  (%rsi,%rax,8), %xmm4
    vdivsd  %xmm8, %xmm4, %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .Lss1
.Lsdone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
.Lret:
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .rodata
    .align  8
.Lthresh:
    .quad   0x0370000000000000      # 2^-968
.Linf:
    .quad   0x7FF0000000000000      # +inf
.Labsmask:
    .quad   0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
