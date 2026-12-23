    .text
    .arch .avx2
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12          # tsteps
    movq  %rsi, %r13          # n
    movq  %rdx, %r14          # A
    movq  %rcx, %r15          # B

    testq %r12, %r12
    jz    .Lreturn

.Louter:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq  $1, %rax
    leaq  -5(%r13), %rcx
    cmpq  %rcx, %rax
    jg    .LvecB_done

.LvecB_loop:
    vmovupd -8(%r14,%rax,8), %ymm0
    vmovupd   (%r14,%rax,8), %ymm1
    vmovupd   8(%r14,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .LC0(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .LvecB_loop

.LvecB_done:
    leaq  -2(%r13), %rcx
    cmpq  %rcx, %rax
    jg    .LB_done

.LscalarB:
    vmovsd -8(%r14,%rax,8), %xmm0
    vaddsd   (%r14,%rax,8), %xmm0, %xmm0
    vaddsd   8(%r14,%rax,8), %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jle     .LscalarB

.LB_done:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq  $1, %rax
    leaq  -5(%r13), %rcx
    cmpq  %rcx, %rax
    jg    .LvecA_done

.LvecA_loop:
    vmovupd -8(%r15,%rax,8), %ymm0
    vmovupd   (%r15,%rax,8), %ymm1
    vmovupd   8(%r15,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .LC0(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .LvecA_loop

.LvecA_done:
    leaq  -2(%r13), %rcx
    cmpq  %rcx, %rax
    jg    .LA_done

.LscalarA:
    vmovsd -8(%r15,%rax,8), %xmm0
    vaddsd   (%r15,%rax,8), %xmm0, %xmm0
    vaddsd   8(%r15,%rax,8), %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jle     .LscalarA

.LA_done:
    decq  %r12
    jnz   .Louter

.Lreturn:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret

.size jacobi1d, .-jacobi1d

    .section .rodata
    .balign 32
.LC0:
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333

    .section .note.GNU-stack,"",@progbits
