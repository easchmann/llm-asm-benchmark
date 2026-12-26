    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Replicate a = XMM0[63:0] across all four lanes of YMM0.
    vmovddup    %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm0

    # RAX = n rounded down to a multiple of four; RCX = current index.
    movq        %rdi, %rax
    andq        $-4, %rax
    xorl        %ecx, %ecx

    .p2align 4
.Lvector_loop:
    cmpq        %rax, %rcx
    jae         .Lscalar_loop

    vmovupd     (%rsi,%rcx,8), %ymm1
    vmovupd     (%rdx,%rcx,8), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      %ymm2, %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rcx,8)

    addq        $4, %rcx
    jmp         .Lvector_loop

    .p2align 4
.Lscalar_loop:
    cmpq        %rdi, %rcx
    jae         .Ldone

    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vmovsd      (%rdx,%rcx,8), %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rcx,8)

    incq        %rcx
    jmp         .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
