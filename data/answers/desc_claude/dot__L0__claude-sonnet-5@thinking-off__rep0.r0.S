/* call-id: 991420 */
.text
.globl dot
.type dot,@function

dot:
    /* rdi = n, rsi = x, rdx = y */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    xorl    %eax, %eax

    cmpq    $16, %rdi
    jl      .Ltail_setup

    movq    %rdi, %rcx
    andq    $-16, %rcx        /* rcx = n rounded down to multiple of 16 */

.Lmain_loop:
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7

    vmovupd (%rdx,%rax,8), %ymm8
    vmovupd 32(%rdx,%rax,8), %ymm9
    vmovupd 64(%rdx,%rax,8), %ymm10
    vmovupd 96(%rdx,%rax,8), %ymm11

    vmulpd  %ymm4, %ymm8, %ymm4
    vmulpd  %ymm5, %ymm9, %ymm5
    vmulpd  %ymm6, %ymm10, %ymm6
    vmulpd  %ymm7, %ymm11, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rcx, %rax
    jl      .Lmain_loop

    /* combine ymm0..3 into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail_setup:
    cmpq    %rdi, %rax
    jge     .Ldone

.Ltail_loop:
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size dot,.-dot
