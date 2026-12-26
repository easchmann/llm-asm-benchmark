    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd      %xmm0, %xmm0, %xmm0      # accumulator (scalar/low lane)
    testq       %rdi, %rdi
    jle         .Ldone

    xorq        %rax, %rax               # index i

    # ---- vector accumulators ----
    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
    vxorpd      %ymm3, %ymm3, %ymm3
    vxorpd      %ymm4, %ymm4, %ymm4

    movq        %rdi, %rcx
    subq        $16, %rcx                # rcx = n - 16
    js          .Ltail4_check            # fewer than 16 elements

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
    jle         .Lloop16

.Ltail4_check:
    # combine the four accumulators
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1

    movq        %rdi, %rcx
    subq        $4, %rcx                 # rcx = n - 4
    js          .Lreduce
    cmpq        %rcx, %rax
    jg          .Lreduce

.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmulpd      (%rdx,%rax,8), %ymm5, %ymm5
    vaddpd      %ymm5, %ymm1, %ymm1
    addq        $4, %rax
    cmpq        %rcx, %rax
    jle         .Lloop4

.Lreduce:
    vextractf128 $1, %ymm1, %xmm6
    vaddpd      %xmm6, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm6
    vaddsd      %xmm6, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

.Lscalar:
    cmpq        %rdi, %rax
    jge         .Ldone
    vmovsd      (%rsi,%rax,8), %xmm5
    vmulsd      (%rdx,%rax,8), %xmm5, %xmm5
    vaddsd      %xmm5, %xmm0, %xmm0
    incq        %rax
    jmp         .Lscalar

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
