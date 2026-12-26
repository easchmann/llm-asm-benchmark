# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
        .text
        .globl  scal
        .type   scal, @function
scal:
        vbroadcastsd %xmm0, %ymm1        # ymm1 = {a,a,a,a}
        xorq    %rax, %rax               # i = 0

        movq    %rdi, %rcx
        andq    $-16, %rcx               # rcx = n rounded down to 16
        jz      .Lv4

.Lloop16:
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
        vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
        vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
        vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
        vmovupd %ymm2, (%rsi,%rax,8)
        vmovupd %ymm3, 32(%rsi,%rax,8)
        vmovupd %ymm4, 64(%rsi,%rax,8)
        vmovupd %ymm5, 96(%rsi,%rax,8)
        addq    $16, %rax
        cmpq    %rcx, %rax
        jb      .Lloop16

.Lv4:
        movq    %rdi, %rcx
        andq    $-4, %rcx                # rcx = n rounded down to 4
        cmpq    %rcx, %rax
        jae     .Lscalar
.Lloop4:
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
        vmovupd %ymm2, (%rsi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4

.Lscalar:
        cmpq    %rdi, %rax
        jae     .Ldone
.Lloop1:
        vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
        vmovsd  %xmm2, (%rsi,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
