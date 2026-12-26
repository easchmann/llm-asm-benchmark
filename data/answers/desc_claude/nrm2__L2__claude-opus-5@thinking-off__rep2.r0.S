    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %xmm0, %xmm0, %xmm0          # scalar/final accumulator
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4

    xorq    %rax, %rax                   # index

    movq    %rdi, %rcx
    subq    $16, %rcx                    # rcx = n - 16
    js      .Ltail4_check

.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmovupd 64(%rsi,%rax,8), %ymm7
    vmovupd 96(%rsi,%rax,8), %ymm8
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3
    vfmadd231pd %ymm8, %ymm8, %ymm4
    addq    $16, %rax
    cmpq    %rcx, %rax
    jle     .Lloop16

.Ltail4_check:
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    movq    %rdi, %rcx
    subq    $4, %rcx                     # rcx = n - 4
    js      .Lreduce
    cmpq    %rcx, %rax
    jg      .Lreduce

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm5
    vfmadd231pd %ymm5, %ymm5, %ymm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .Lloop4

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm5
    vfmadd231sd %xmm5, %xmm5, %xmm0
    incq    %rax
    jmp     .Lscalar

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
