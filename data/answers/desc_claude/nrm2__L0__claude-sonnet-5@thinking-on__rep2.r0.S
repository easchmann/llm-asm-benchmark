    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator (4 lanes)
    xor     %rax, %rax            # index

    mov     %rdi, %rcx
    shr     $2, %rcx              # number of 4-element blocks
    mov     %rdi, %rdx
    and     $3, %rdx              # remainder count (0..3)

    test    %rcx, %rcx
    jz      .Ltail_setup

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    dec     %rcx
    jnz     .Lloop4

.Ltail_setup:
    # Horizontal-sum the 4 lanes in ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    test    %rdx, %rdx
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    dec     %rdx
    jnz     .Ltail_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
