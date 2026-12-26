    .globl nrm2
    .type nrm2, @function
nrm2:
    movq    %rdi, %rcx
    movq    %rsi, %rdi
    mov     $-4, %rax
    and     %rdi, %rax
    vzeroall
    vzeroupper
    .LC0:
    cmp     %rax, %rcx
    jb      .L2
    vzeroupper
    ret
.L2:
    .p2align 4
.L3:
    vmovupd (%rdi,%rcx,8), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    leaq    4(%rcx), %rcx
    cmp     %rax, %rcx
    jge     .L3
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm0, %ymm1, %ymm1
    vmovhpd $4(%rdi,%rcx,8), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm0, %ymm1, %ymm1
    vmovlps (%rdi,%rcx,8), %xmm0
    vmulpd  %xmm0, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm1
    vzeroupper
    ret
