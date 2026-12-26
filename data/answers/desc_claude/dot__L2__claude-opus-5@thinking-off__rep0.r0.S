    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd      %xmm0, %xmm0, %xmm0          # acc0 (scalar/low lanes)
    testq       %rdi, %rdi
    jle         .Ldone

    xorq        %rcx, %rcx                   # i = 0

    # ---- main loop: 16 doubles per iteration (4 ymm accumulators) ----
    movq        %rdi, %r8
    andq        $-16, %r8                    # r8 = n rounded down to 16
    jz          .Lafter16

    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
    vxorpd      %ymm3, %ymm3, %ymm3
    vxorpd      %ymm4, %ymm4, %ymm4

.Lloop16:
    vmovupd     (%rsi,%rcx,8), %ymm5
    vmovupd     32(%rsi,%rcx,8), %ymm6
    vmovupd     64(%rsi,%rcx,8), %ymm7
    vmovupd     96(%rsi,%rcx,8), %ymm8

    vmulpd      (%rdx,%rcx,8), %ymm5, %ymm5
    vmulpd      32(%rdx,%rcx,8), %ymm6, %ymm6
    vmulpd      64(%rdx,%rcx,8), %ymm7, %ymm7
    vmulpd      96(%rdx,%rcx,8), %ymm8, %ymm8

    vaddpd      %ymm5, %ymm1, %ymm1
    vaddpd      %ymm6, %ymm2, %ymm2
    vaddpd      %ymm7, %ymm3, %ymm3
    vaddpd      %ymm8, %ymm4, %ymm4

    addq        $16, %rcx
    cmpq        %r8, %rcx
    jb          .Lloop16

    # reduce the four ymm accumulators
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1          # 2 doubles
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

.Lafter16:
    # ---- 4-at-a-time loop ----
    movq        %rdi, %r8
    andq        $-4, %r8
    cmpq        %r8, %rcx
    jae         .Lafter4

    vxorpd      %ymm1, %ymm1, %ymm1
.Lloop4:
    vmovupd     (%rsi,%rcx,8), %ymm5
    vmulpd      (%rdx,%rcx,8), %ymm5, %ymm5
    vaddpd      %ymm5, %ymm1, %ymm1
    addq        $4, %rcx
    cmpq        %r8, %rcx
    jb          .Lloop4

    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

.Lafter4:
    # ---- scalar tail ----
    cmpq        %rdi, %rcx
    jae         .Ldone
.Lloop1:
    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    incq        %rcx
    cmpq        %rdi, %rcx
    jb          .Lloop1

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
