# void axpy(long n, double a, const double *x, double *y)
# System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    vmovsd      %xmm0, %xmm0, %xmm2        # keep scalar a in xmm2 (low lane)
    vbroadcastsd %xmm0, %ymm0              # ymm0 = {a,a,a,a}  (AVX2)
    xorq        %rax, %rax                 # i = 0

    # Main loop: 8 doubles per iteration
    movq        %rdi, %rcx
    andq        $-8, %rcx                  # rcx = n rounded down to multiple of 8
    jz          .Lvec4

.Lloop8:
    vmulpd      (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd      32(%rsi,%rax,8), %ymm0, %ymm3
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd      32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm3, 32(%rdx,%rax,8)
    addq        $8, %rax
    cmpq        %rcx, %rax
    jb          .Lloop8

.Lvec4:
    # One possible 4-wide step
    movq        %rdi, %rcx
    subq        %rax, %rcx                 # remaining
    cmpq        $4, %rcx
    jb          .Ltail
    vmulpd      (%rsi,%rax,8), %ymm0, %ymm1
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rax,8)
    addq        $4, %rax

.Ltail:
    cmpq        %rdi, %rax
    jae         .Ldone
.Lloop1:
    vmulsd      (%rsi,%rax,8), %xmm2, %xmm1
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)
    incq        %rax
    cmpq        %rdi, %rax
    jb          .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
