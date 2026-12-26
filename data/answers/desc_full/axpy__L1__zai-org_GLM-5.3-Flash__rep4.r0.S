    .text
    .globl axpy
    .type axpy, @function
# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    # a in all four lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # save n
    movq            %rdi, %rax

    # number of 16-element (4x ymm) blocks
    movq            %rdi, %rcx
    shrq            $4, %rcx
    testq           %rcx, %rcx
    je              .Ltail16

.Lloop16:
    vmovupd         (%rdx), %ymm1
    vfmadd231pd     (%rsi), %ymm0, %ymm1
    vmovupd         32(%rdx), %ymm2
    vfmadd231pd     32(%rsi), %ymm0, %ymm2
    vmovupd         64(%rdx), %ymm3
    vfmadd231pd     64(%rsi), %ymm0, %ymm3
    vmovupd         96(%rdx), %ymm4
    vfmadd231pd     96(%rsi), %ymm0, %ymm4
    vmovupd         %ymm1, (%rdx)
    vmovupd         %ymm2, 32(%rdx)
    vmovupd         %ymm3, 64(%rdx)
    vmovupd         %ymm4, 96(%rdx)
    addq            $128, %rsi
    addq            $128, %rdx
    decq            %rcx
    jne             .Lloop16

.Ltail16:
    # remaining = n % 16
    andq            $15, %rax
    # number of 4-element blocks
    movq            %rax, %rcx
    shrq            $2, %rcx
    testq           %rcx, %rcx
    je              .Lscalar

.Lloop4:
    vmovupd         (%rdx), %ymm1
    vfmadd231pd     (%rsi), %ymm0, %ymm1
    vmovupd         %ymm1, (%rdx)
    addq            $32, %rsi
    addq            $32, %rdx
    decq            %rcx
    jne             .Lloop4

.Lscalar:
    # remaining = remaining % 4
    andl            $3, %eax
    testl           %eax, %eax
    je              .Ldone

.Lloop1:
    vmovsd          (%rdx), %xmm1
    vfmadd231sd     (%rsi), %xmm0, %xmm1
    vmovsd          %xmm1, (%rdx)
    addq            $8, %rsi
    addq            $8, %rdx
    decl            %eax
    jne             .Lloop1

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
