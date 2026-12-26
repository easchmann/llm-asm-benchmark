    .text
    .p2align 4
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast a to all four lanes of ymm0 using AVX instructions.
    vmovddup    %xmm0, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm0

    # Process four elements per iteration.
    movq        %rdi, %rcx
    andq        $-4, %rcx
    jz          .Ltail

    xorl        %eax, %eax
    .p2align 4
.Lvector_loop:
    vmovupd     (%rsi,%rax,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rax,8)

    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lvector_loop

    leaq        (%rsi,%rcx,8), %rsi
    leaq        (%rdx,%rcx,8), %rdx
    subq        %rcx, %rdi

.Ltail:
    testq       %rdi, %rdi
    jz          .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd      (%rsi), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vaddsd      (%rdx), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx)

    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jnz         .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
