        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # rdi = n, xmm0 = a, rsi = x, rdx = y
        cmpq    $4, %rdi
        jb      .Lscalar

        # Broadcast a to all four lanes of ymm1.
        vunpcklpd       %xmm0, %xmm0, %xmm1
        vinsertf128     $1, %xmm1, %ymm1, %ymm1

        # Process n rounded down to a multiple of four elements.
        movq    %rdi, %rax
        andq    $-4, %rax
        leaq    (%rsi,%rax,8), %rcx

        .p2align 4
.Lvector_loop:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rdx), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        cmpq    %rcx, %rsi
        jne     .Lvector_loop

        # Handle the remaining zero to three elements.
        andq    $3, %rdi
        jz      .Ldone

.Lscalar:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%rdx), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
