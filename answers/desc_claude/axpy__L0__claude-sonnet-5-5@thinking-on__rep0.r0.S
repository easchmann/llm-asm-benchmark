    .text
    .globl axpy
    .type axpy, @function
# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    unpcklpd %xmm0, %xmm0          # broadcast a to both lanes
    xorl    %eax, %eax             # i = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx               # number of 4-element blocks
    jz      .Ltail

    .p2align 4
.Lloop:
    movupd  (%rsi,%rax,8), %xmm1
    movupd  16(%rsi,%rax,8), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    movupd  16(%rdx,%rax,8), %xmm4
    addpd   %xmm3, %xmm1
    addpd   %xmm4, %xmm2
    movupd  %xmm1, (%rdx,%rax,8)
    movupd  %xmm2, 16(%rdx,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     .Lloop

.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone
.Ltail_loop:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_loop
.Ldone:
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
