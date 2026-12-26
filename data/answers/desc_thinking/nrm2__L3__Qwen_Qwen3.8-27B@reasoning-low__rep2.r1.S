.code64
.globl nrm2
.type nrm2, @function
.text
nrm2:
    mov     %rdi, %rax
    vxorpd  %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1

    cmp     $4, %rax
    jb      .Ltail

.Lmain:
    vmovupd (%rsi), %xmm2
    vmovupd 16(%rsi), %xmm3
    vmulpd  %xmm2, %xmm2
    vmulpd  %xmm3, %xmm3
    vaddpd  %xmm2, %xmm0
    vaddpd  %xmm3, %xmm1
    add     $32, %rsi
    sub     $4, %rax
    cmp     $4, %rax
    jae     .Lmain

.Ltail:
    test    %rax, %rax
    jz      .Lcombine

    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    dec     %rax
    jz      .Lcombine

    vmovsd  8(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    dec     %rax
    jz      .Lcombine

    vmovsd  16(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2
    addsd   %xmm2, %xmm0

.Lcombine:
    vaddpd  %xmm1, %xmm0
    vshufpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0
    vsqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
