.globl axpy
.type axpy, @function

axpy:
    /* n = rdi, a = xmm0, x = rsi, y = rdx */
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rcx
    xorq    %rax, %rax

    /* process 4 doubles at a time with AVX */
    movq    %rcx, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .Ltail_setup

.Lavx_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd213pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    decq    %r8
    jnz     .Lavx_loop

.Ltail_setup:
    /* remaining = n - rax */
    movq    %rcx, %r9
    subq    %rax, %r9
    testq   %r9, %r9
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd213sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    decq    %r9
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
