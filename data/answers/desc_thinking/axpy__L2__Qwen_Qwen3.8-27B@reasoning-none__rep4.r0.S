    .globl axpy
    .type axpy, @function

axpy:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movsd   %xmm0, %xmm15
    movq    %rsi, %r14
    movq    %rdx, %r15

    vbroadcastsd %xmm15, %ymm4

    cmpq    $8, %r12
    jl      .Laxpy_tail

.Laxpy_main:
    vmovapd (%r14),       %ymm0
    vmovapd 32(%r14),     %ymm1
    vmovapd (%r15),       %ymm2
    vmovapd 32(%r15),     %ymm3
    vmulpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovapd %ymm0, (%r15)
    vmovapd %ymm1, 32(%r15)
    addq    $64, %r14
    addq    $64, %r15
    subq    $8, %r12
    cmpq    $8, %r12
    jge     .Laxpy_main

.Laxpy_tail:
    # Scalar loop for remaining 0-7 elements
    cmpq    $0, %r12
    jle     .Laxpy_done

.Laxpy_scalar:
    movsd   (%r14), %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    movsd   (%r15), %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r15)
    addq    $8, %r14
    addq    $8, %r15
    decq    %r12
    cmpq    $0, %r12
    jg      .Laxpy_scalar

.Laxpy_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size axpy, .-axpy
