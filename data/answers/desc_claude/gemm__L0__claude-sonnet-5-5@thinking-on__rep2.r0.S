    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    vbroadcastsd %xmm1, %ymm1        # beta in all lanes (low lane still valid for scalar)
    movq    %rsi, %rbx
    andq    $-4, %rbx                # nj rounded down to multiple of 4
    testq   %rdi, %rdi
    jz      .Ldone
.Li:
    xorl    %eax, %eax
.Lscale4:
    cmpq    %rbx, %rax
    jae     .Lscale1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale4
.Lscale1:
    cmpq    %rsi, %rax
    jae     .Lscdone
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale1
.Lscdone:
    xorl    %r10d, %r10d             # k
    movq    %r9, %r11                # current B row
.Lk:
    cmpq    %rdx, %r10
    jae     .Lkdone
    vmulsd  (%r8,%r10,8), %xmm0, %xmm2   # alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax
.Lj4:
    cmpq    %rbx, %rax
    jae     .Lj1
    vmulpd  (%r11,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %rax
    jae     .Lnext
    vmulsd  (%r11,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj1
.Lnext:
    incq    %r10
    leaq    (%r11,%rsi,8), %r11
    jmp     .Lk
.Lkdone:
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Li
.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
