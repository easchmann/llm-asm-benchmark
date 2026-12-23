    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd      %xmm0, %xmm0, %xmm0      # scalar accumulator
    testq       %rdi, %rdi
    jle         .Ldone

    vxorpd      %ymm1, %ymm1, %ymm1      # acc0
    vxorpd      %ymm2, %ymm2, %ymm2      # acc1
    vxorpd      %ymm3, %ymm3, %ymm3      # acc2
    vxorpd      %ymm4, %ymm4, %ymm4      # acc3

    xorq        %rax, %rax               # index i

    movq        %rdi, %rcx
    andq        $-16, %rcx               # count rounded down to multiple of 16
    jz          .Ltail4

.Lloop16:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmovupd     32(%rsi,%rax,8), %ymm6
    vmovupd     64(%rsi,%rax,8), %ymm7
    vmovupd     96(%rsi,%rax,8), %ymm8

    vmulpd      (%rdx,%rax,8), %ymm5, %ymm5
    vmulpd      32(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd      64(%rdx,%rax,8), %ymm7, %ymm7
    vmulpd      96(%rdx,%rax,8), %ymm8, %ymm8

    vaddpd      %ymm5, %ymm1, %ymm1
    vaddpd      %ymm6, %ymm2, %ymm2
    vaddpd      %ymm7, %ymm3, %ymm3
    vaddpd      %ymm8, %ymm4, %ymm4

    addq        $16, %rax
    cmpq        %rcx, %rax
    jb          .Lloop16

.Ltail4:
    # combine the four vector accumulators
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1

    movq        %rdi, %rcx
    andq        $-4, %rcx
    cmpq        %rcx, %rax
    jae         .Lreduce

.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmulpd      (%rdx,%rax,8), %ymm5, %ymm5
    vaddpd      %ymm5, %ymm1, %ymm1
    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lloop4

.Lreduce:
    vextractf128 $1, %ymm1, %xmm6
    vaddpd      %xmm6, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm6
    vaddsd      %xmm6, %xmm1, %xmm0

    cmpq        %rdi, %rax
    jae         .Ldone

.Lloop1:
    vmovsd      (%rsi,%rax,8), %xmm5
    vmulsd      (%rdx,%rax,8), %xmm5, %xmm5
    vaddsd      %xmm5, %xmm0, %xmm0
    addq        $1, %rax
    cmpq        %rdi, %rax
    jb          .Lloop1

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
