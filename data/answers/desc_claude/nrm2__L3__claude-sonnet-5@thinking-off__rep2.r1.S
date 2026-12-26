/* call-id: 749655 */
.text
.globl nrm2
.type nrm2,@function

nrm2:
    xorpd   %xmm0, %xmm0
    testq   %rdi, %rdi
    jle     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rax, %rax

    movq    %rdi, %rcx
    shrq    $4, %rcx
    jz      .Lrem_setup

.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5

    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $16, %rax
    decq    %rcx
    jnz     .Lloop16

    vaddpd  %ymm1, %ymm0, %ymm0

.Lrem_setup:
    movq    %rdi, %rcx
    andq    $15, %rcx
    jz      .Lhreduce

    movq    %rax, %r8
    /* process remaining with 4-wide chunks where possible */
.Lrem4_check:
    cmpq    $4, %rcx
    jl      .Lrem_scalar_setup
    vmovupd (%rsi,%r8,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r8
    subq    $4, %rcx
    jmp     .Lrem4_check

.Lrem_scalar_setup:
    vxorpd  %xmm2, %xmm2, %xmm2
    testq   %rcx, %rcx
    jz      .Lreduce_final

.Lrem_scalar:
    vmovsd  (%rsi,%r8,8), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r8
    decq    %rcx
    jnz     .Lrem_scalar

.Lreduce_final:
    /* add xmm2 (scalar accumulation) into low 64 bits of ymm0's lane sum */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lhreduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Ldone:
    ret

.size nrm2,.-nrm2
