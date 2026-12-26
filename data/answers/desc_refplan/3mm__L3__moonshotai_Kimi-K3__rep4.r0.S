    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

.macro MMM PREG, RREG, QREG, XPTR, YPTR, ZPTR
    movq    \XPTR, %r13
    movq    \YPTR, %r14
    movq    \ZPTR, %r12
    movq    \QREG, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx
.Lmm3_i\@:
    cmpq    \PREG, %rbx
    jge     .Lmm3_idone\@
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
.Lmm3_zv\@:
    cmpq    %r10, %rax
    jae     .Lmm3_zs\@
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zv\@
.Lmm3_zs\@:
    cmpq    \QREG, %rax
    jae     .Lmm3_kinit\@
    vmovsd  %xmm2, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lmm3_zs\@
.Lmm3_kinit\@:
    xorl    %ebp, %ebp
    movq    %r12, %r15
.Lmm3_k\@:
    cmpq    \RREG, %rbp
    jge     .Lmm3_kdone\@
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax
.Lmm3_jv\@:
    cmpq    %r10, %rax
    jae     .Lmm3_js\@
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_jv\@
.Lmm3_js\@:
    cmpq    \QREG, %rax
    jae     .Lmm3_jdone\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lmm3_js\@
.Lmm3_jdone\@:
    leaq    (%r15,\QREG,8), %r15
    addq    $1, %rbp
    jmp     .Lmm3_k\@
.Lmm3_kdone\@:
    leaq    (%r13,\QREG,8), %r13
    leaq    (%r14,\RREG,8), %r14
    addq    $1, %rbx
    jmp     .Lmm3_i\@
.Lmm3_idone\@:
.endm

    MMM %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)
    MMM %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)
    MMM %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   mm3, .-mm3
