    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %xmm0, %xmm0, %xmm0          # accumulator (scalar / low lane)
    testq   %rdi, %rdi
    jle     .Ldone_scalar

    vxorpd  %ymm1, %ymm1, %ymm1          # acc0
    vxorpd  %ymm2, %ymm2, %ymm2          # acc1
    vxorpd  %ymm3, %ymm3, %ymm3          # acc2
    vxorpd  %ymm4, %ymm4, %ymm4          # acc3

    movq    %rdi, %rcx                   # remaining
    xorq    %rax, %rax                   # index

    # --- main loop: 16 doubles per iteration ---
    movq    %rcx, %rdx
    andq    $-16, %rdx                   # count of elements handled by 16-wide loop
    jz      .Lloop4_setup
.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmovupd 64(%rsi,%rax,8), %ymm7
    vmovupd 96(%rsi,%rax,8), %ymm8
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vmulpd  %ymm8, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $16, %rax
    subq    $16, %rdx
    jnz     .Lloop16

.Lloop4_setup:
    movq    %rdi, %rdx
    subq    %rax, %rdx                   # remaining elements
    movq    %rdx, %r8
    andq    $-4, %r8
    jz      .Ltail_setup
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rax
    subq    $4, %r8
    jnz     .Lloop4

.Ltail_setup:
    # combine the four 256-bit accumulators
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

    # --- scalar tail ---
    cmpq    %rdi, %rax
    jge     .Ldone
.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Ldone_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
