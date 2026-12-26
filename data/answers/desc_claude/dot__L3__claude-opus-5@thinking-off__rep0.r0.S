    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
dot:
    vxorpd      %xmm0, %xmm0, %xmm0        # accumulator (scalar / low lane)
    testq       %rdi, %rdi
    jle         .Ldone

    vxorpd      %ymm1, %ymm1, %ymm1        # acc0
    vxorpd      %ymm2, %ymm2, %ymm2        # acc1
    vxorpd      %ymm3, %ymm3, %ymm3        # acc2
    vxorpd      %ymm4, %ymm4, %ymm4        # acc3

    xorq        %rcx, %rcx                 # index i = 0

    movq        %rdi, %r8
    andq        $-16, %r8                  # count of elements in 16-wide body
    jz          .Lafter16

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

.Lafter16:
    # combine the four accumulators
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1

    movq        %rdi, %r8
    andq        $-4, %r8                   # count of elements in 4-wide body
    cmpq        %r8, %rcx
    jae         .Lafter4

.Lloop4:
    vmovupd     (%rsi,%rcx,8), %ymm5
    vmulpd      (%rdx,%rcx,8), %ymm5, %ymm5
    vaddpd      %ymm5, %ymm1, %ymm1
    addq        $4, %rcx
    cmpq        %r8, %rcx
    jb          .Lloop4

.Lafter4:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm0

    cmpq        %rdi, %rcx
    jae         .Ldone

.Lloop1:
    vmovsd      (%rsi,%rcx,8), %xmm5
    vmulsd      (%rdx,%rcx,8), %xmm5, %xmm5
    vaddsd      %xmm5, %xmm0, %xmm0
    incq        %rcx
    cmpq        %rdi, %rcx
    jb          .Lloop1

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
