    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %xmm0, %xmm0, %xmm0          # accumulator (scalar/low lanes)
    testq   %rdi, %rdi
    jle     .Ldone_scalar                # defensive: n <= 0 -> 0.0

    vxorpd  %ymm1, %ymm1, %ymm1          # acc0
    vxorpd  %ymm2, %ymm2, %ymm2          # acc1
    vxorpd  %ymm3, %ymm3, %ymm3          # acc2
    vxorpd  %ymm4, %ymm4, %ymm4          # acc3

    xorq    %rax, %rax                   # i = 0

    movq    %rdi, %rcx
    andq    $-16, %rcx                   # count of elements in 16-wide body
    jz      .Ltail8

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
    cmpq    %rcx, %rax
    jb      .Lloop16

.Ltail8:
    # combine the four accumulators
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    movq    %rdi, %rcx
    subq    %rax, %rcx                   # remaining elements
    cmpq    $8, %rcx
    jb      .Ltail4
    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm1, %ymm1
    addq    $8, %rax
    subq    $8, %rcx

.Ltail4:
    cmpq    $4, %rcx
    jb      .Lreduce
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rax
    subq    $4, %rcx

.Lreduce:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # scalar remainder (0..3 elements)
    testq   %rcx, %rcx
    jz      .Ldone

.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rax
    decq    %rcx
    jnz     .Lloop1

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Ldone_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
