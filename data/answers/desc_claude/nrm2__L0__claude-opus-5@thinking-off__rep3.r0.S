    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xorq    %rax, %rax                   # i = 0

    # --- main loop: 16 doubles per iteration ---
    movq    %rdi, %rcx
    subq    $16, %rcx
    js      .Ltail8
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rcx, %rax
    jle     .Lloop16

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

.Ltail8:
    # --- 4 doubles per iteration ---
    movq    %rdi, %rcx
    subq    $4, %rcx
    js      .Lfold
    cmpq    %rcx, %rax
    jg      .Lfold
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm1, %xmm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .Lloop4

.Lfold:
    # fold xmm1 into xmm0, then fold the two lanes of xmm0
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # --- scalar remainder ---
    cmpq    %rdi, %rax
    jge     .Ldone
.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Lloop1

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
