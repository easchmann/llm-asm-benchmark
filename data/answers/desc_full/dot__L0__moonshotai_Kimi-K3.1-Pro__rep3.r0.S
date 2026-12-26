        .text
        .p2align 4
        .globl dot
        .type dot, @function
dot:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %eax, %eax

        movq    %rdi, %rcx
        andq    $-16, %rcx
        jz      .Lcombine

        .p2align 4
.Lloop16:
        vmovupd   (%rsi,%rax,8), %ymm1
        vmulpd    (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd    %ymm1, %ymm0, %ymm0

        vmovupd 32(%rsi,%rax,8), %ymm1
        vmulpd   32(%rdx,%rax,8), %ymm1, %ymm1
        vaddpd    %ymm1, %ymm2, %ymm2

        vmovupd 64(%rsi,%rax,8), %ymm1
        vmulpd   64(%rdx,%rax,8), %ymm1, %ymm1
        vaddpd    %ymm1, %ymm3, %ymm3

        vmovupd 96(%rsi,%rax,8), %ymm1
        vmulpd   96(%rdx,%rax,8), %ymm1, %ymm1
        vaddpd    %ymm1, %ymm4, %ymm4

        addq    $16, %rax
        cmpq    %rcx, %rax
        jb      .Lloop16

.Lcombine:
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        movq    %rdi, %rcx
        andq    $-4, %rcx
        cmpq    %rcx, %rax
        jae     .Lreduce

        .p2align 4
.Lloop4:
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        cmpq    %rdi, %rax
        jae     .Ldone

        .p2align 4
.Ltail:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ltail

.Ldone:
        vzeroupper
        ret
        .size dot, .-dot

        .section .note.GNU-stack,"",@progbits
