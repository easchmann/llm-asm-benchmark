    .text
    .globl axpy
    .type axpy, @function
# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    vmovsd      %xmm0, %xmm0, %xmm2          # scalar copy of a
    vbroadcastsd %xmm0, %ymm0                # ymm0 = {a,a,a,a}
    xorq        %rax, %rax                   # i = 0

    movq        %rdi, %rcx
    andq        $-8, %rcx                    # n rounded down to multiple of 8
    jz          .Lafter8
.Lloop8:
    vmovupd     (%rsi,%rax,8), %ymm1
    vmovupd     32(%rsi,%rax,8), %ymm3
    vmulpd      %ymm0, %ymm1, %ymm1
    vmulpd      %ymm0, %ymm3, %ymm3
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd      32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm3, 32(%rdx,%rax,8)
    addq        $8, %rax
    cmpq        %rcx, %rax
    jb          .Lloop8
.Lafter8:
    movq        %rdi, %rcx
    andq        $-4, %rcx
    cmpq        %rcx, %rax
    jae         .Ltail
    vmovupd     (%rsi,%rax,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rax,8)
    addq        $4, %rax
.Ltail:
    cmpq        %rdi, %rax
    jae         .Ldone
.Lloop1:
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      %xmm2, %xmm1, %xmm1
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)
    incq        %rax
    cmpq        %rdi, %rax
    jb          .Lloop1
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
