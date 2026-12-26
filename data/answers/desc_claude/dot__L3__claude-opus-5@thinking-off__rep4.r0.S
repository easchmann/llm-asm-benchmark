    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
dot:
    vxorpd      %xmm0, %xmm0, %xmm0        # accumulator (scalar / low lane)
    testq       %rdi, %rdi
    jle         .Ldone_scalar

    vxorpd      %ymm1, %ymm1, %ymm1        # acc0
    vxorpd      %ymm2, %ymm2, %ymm2        # acc1
    vxorpd      %ymm3, %ymm3, %ymm3        # acc2
    vxorpd      %ymm4, %ymm4, %ymm4        # acc3

    movq        %rdi, %rcx                 # remaining
    xorq        %rax, %rax                 # index

    # ---- main loop: 16 doubles per iteration ----
    movq        %rcx, %r8
    shrq        $4, %r8                    # number of 16-blocks
    testq       %r8, %r8
    je          .Lblk4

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
    decq        %r8
    jne         .Lloop16

.Lblk4:
    # ---- combine the four accumulators ----
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1

    movq        %rdi, %rcx
    subq        %rax, %rcx                 # remaining elements

    # ---- 4 doubles at a time ----
    cmpq        $4, %rcx
    jb          .Lreduce

.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmulpd      (%rdx,%rax,8), %ymm5, %ymm5
    vaddpd      %ymm5, %ymm1, %ymm1
    addq        $4, %rax
    subq        $4, %rcx
    cmpq        $4, %rcx
    jae         .Lloop4

.Lreduce:
    # horizontal sum of ymm1 -> xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm0

    # ---- tail: one element at a time ----
    testq       %rcx, %rcx
    je          .Ldone

.Lloop1:
    vmovsd      (%rsi,%rax,8), %xmm5
    vmulsd      (%rdx,%rax,8), %xmm5, %xmm5
    vaddsd      %xmm5, %xmm0, %xmm0
    addq        $1, %rax
    decq        %rcx
    jne         .Lloop1

.Ldone:
    vzeroupper
.Ldone_scalar:
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
