    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %xmm0, %xmm0, %xmm0          # accumulator (low lane result)
    testq   %rdi, %rdi
    jle     .Ldone_scalar

    vxorpd  %ymm1, %ymm1, %ymm1          # acc0
    vxorpd  %ymm2, %ymm2, %ymm2          # acc1
    vxorpd  %ymm3, %ymm3, %ymm3          # acc2
    vxorpd  %ymm4, %ymm4, %ymm4          # acc3

    movq    %rdi, %rcx
    movq    %rsi, %rax

    # --- 16 doubles per iteration ---
    movq    %rcx, %rdx
    shrq    $4, %rdx
    testq   %rdx, %rdx
    je      .Ltail4_setup

.Lloop16:
    vmovupd 0(%rax),   %ymm5
    vmovupd 32(%rax),  %ymm6
    vmovupd 64(%rax),  %ymm7
    vmovupd 96(%rax),  %ymm8
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3
    vfmadd231pd %ymm8, %ymm8, %ymm4
    addq    $128, %rax
    decq    %rdx
    jne     .Lloop16

    andq    $15, %rcx

.Ltail4_setup:
    movq    %rcx, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    je      .Ltail1_setup

.Lloop4:
    vmovupd 0(%rax), %ymm5
    vfmadd231pd %ymm5, %ymm5, %ymm1
    addq    $32, %rax
    decq    %rdx
    jne     .Lloop4

    andq    $3, %rcx

.Ltail1_setup:
    # horizontal reduce ymm1..ymm4
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

    testq   %rcx, %rcx
    je      .Ldone_scalar

.Lloop1:
    vmovsd  (%rax), %xmm5
    vfmadd231sd %xmm5, %xmm5, %xmm0
    addq    $8, %rax
    decq    %rcx
    jne     .Lloop1

.Ldone_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
