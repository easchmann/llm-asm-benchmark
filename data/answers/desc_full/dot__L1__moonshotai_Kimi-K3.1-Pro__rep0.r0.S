    .text
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %eax, %eax
    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Lafter_blocks

    .p2align 4
.Lblock_loop:
    vmovupd   (%rsi,%rax,8), %ymm4
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd  32(%rsi,%rax,8), %ymm4
    vmulpd   32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd  64(%rsi,%rax,8), %ymm4
    vmulpd   64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd  96(%rsi,%rax,8), %ymm4
    vmulpd   96(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lblock_loop

.Lafter_blocks:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    movq    %rdi, %rcx
    subq    %rax, %rcx

.Lvector_tail:
    cmpq    $4, %rcx
    jb      .Lhorizontal_sum

    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rax
    subq    $4, %rcx
    jmp     .Lvector_tail

.Lhorizontal_sum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_tail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    decq    %rcx
    jnz     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
