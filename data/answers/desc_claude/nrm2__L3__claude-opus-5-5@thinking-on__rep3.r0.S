    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rdi, %rdx
    andq    $-16, %rdx
    testq   %rdx, %rdx
    jz      .Lreduce
.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm4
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
    jb      .Lloop16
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
    jae     .Lcheck
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail
.Lcheck:
    vucomisd .Lthresh(%rip), %xmm0
    jp      .Lfast              # NaN -> sqrt gives NaN
    jb      .Lscaled            # possible underflow
    vucomisd .Linf(%rip), %xmm0
    je      .Lscaled            # overflow
.Lfast:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lscaled:
    # find max |x_i|
    vmovsd  .Labsmask(%rip), %xmm5
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %eax, %eax
.Lmaxloop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vandpd  %xmm5, %xmm1, %xmm1
    vmaxsd  %xmm2, %xmm1, %xmm2
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lmaxloop
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm2
    je      .Lretzero
    vucomisd .Linf(%rip), %xmm2
    je      .Lretmax
    vmovsd  .Lone(%rip), %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3     # xmm3 = 1/max
    xorl    %eax, %eax
.Lsumloop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lsumloop
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vzeroupper
    ret
.Lretmax:
    vmovapd %xmm2, %xmm0
.Lretzero:
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lthresh:
    .quad   0x07B0000000000000      # 2^-900
.Linf:
    .quad   0x7FF0000000000000
.Lone:
    .quad   0x3FF0000000000000

    .section .note.GNU-stack,"",@progbits
