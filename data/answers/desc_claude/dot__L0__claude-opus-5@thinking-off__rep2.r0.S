    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
dot:
    vxorpd      %xmm0, %xmm0, %xmm0     # scalar result / acc0 low
    testq       %rdi, %rdi
    jle         .Ldone

    xorq        %rax, %rax              # i = 0

    # ---- check if at least 16 elements for the wide loop ----
    movq        %rdi, %rcx
    subq        $16, %rcx
    js          .Lcheck4

    vxorpd      %ymm1, %ymm1, %ymm1     # acc0
    vxorpd      %ymm2, %ymm2, %ymm2     # acc1
    vxorpd      %ymm3, %ymm3, %ymm3     # acc2
    vxorpd      %ymm4, %ymm4, %ymm4     # acc3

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

    # ---- horizontal reduction of the four accumulators ----
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1

    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1     # [a0+a2, a1+a3]
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm0

.Lcheck4:
    # ---- 4-at-a-time loop ----
    movq        %rdi, %rcx
    subq        $4, %rcx
    cmpq        %rcx, %rax
    jg          .Ltail

.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmulpd      (%rdx,%rax,8), %ymm5, %ymm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd      %xmm6, %xmm5, %xmm5
    vunpckhpd   %xmm5, %xmm5, %xmm6
    vaddsd      %xmm5, %xmm0, %xmm0
    vaddsd      %xmm6, %xmm0, %xmm0
    addq        $4, %rax
    cmpq        %rcx, %rax
    jle         .Lloop4

.Ltail:
    cmpq        %rdi, %rax
    jge         .Lcleanup

.Lloop1:
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    incq        %rax
    cmpq        %rdi, %rax
    jl          .Lloop1

.Lcleanup:
    vzeroupper
.Ldone:
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
