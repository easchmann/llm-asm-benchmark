    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)

syrk:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdx, %xmm15
    movq    %rcx, %xmm14

    movq    %rdi, %r8
    imul    %r8, %r8
    shll    $3, %r8d
    movl    $16, %r9d

    .byte   0x0F, 0x1D, 0x00

    .byte   0x62

    ret
    .size syrk, .-syrk
