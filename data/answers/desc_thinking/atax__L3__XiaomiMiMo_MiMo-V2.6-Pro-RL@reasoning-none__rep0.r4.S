.globl atax
.type  atax, @function

atax:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp       // keep 16-byte alignment; also used for saved m

    movq  %rdi, %r15      // m
    movq  %rsi, %r14      // n
    movq  %rdx, %rax      // A ptr
    movq  %rcx, %r12      // x ptr
    movq  %r8,  %rbx      // y ptr
    movq  %r9,  %r8       // tmp ptr

    testq %r14, %r14
    jz    done

    testq %r15, %r15
    jz    zero_y

    // ------------------- tmp[i] = A[i,:] * x ----------------------
rowloop:
    vxorpd   %ymm0, %ymm0, %ymm0
    movq     %r14, %rcx
    movq     %r12, %rdx
    cmpl     $4, %ecx
    jb   L2

L3:
    vmovupd  (%rax), %ymm1
    vmovupd  (%rdx), %ymm2
    vmulpd   %ymm1, %ymm2, %ymm3
    vaddpd   %ymm3, %ymm0, %ymm0
    addq     $32, %rax
    addq     $32, %rdx
    subq     $4, %rcx
    cmpl     $4, %ecx
    jae  L3

L2:
    testq    %rcx, %rcx
    jz   L1

L4:
    vmovsd   (%rax), %xmm1
    vmulsd   (%rdx), %xmm1, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    addq     $8, %rax
    addq     $8, %rdx
    decq     %rcx
    jnz  L4

L1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    vmovsd   %xmm0, (%r8)
    addq     $8, %r8
    decq     %r15
    jnz  rowloop

    // ------------------- y = A^T * tmp ---------------------------
zero_y:
    vxorpd   %ymm0, %ymm0, %ymm0
    vmovupd  %ymm0, (%rbx)
    vmovupd  %ymm0, 32(%rbx)
    vmovupd  %ymm0, 64(%rbx)
    vmovupd  %ymm0, 96(%rbx)

    movq  %rbp, %rsp
    subq  $48, %rsp
    movq  %rsp, %r10
    movq  %r10, %r11

    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rbx)
    vmovupd %ymm0, 32(%rbx)

    movq     %rdx, %rax
    movq     %r9,  %r8
zero_y_loop:
    movq     %r12, %rdx
    movq     %r13, %rcx
    vmovsd   (%rdx), %xmm1
    vmulsd   (%rax), %xmm1, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    addq     $8, %rdx
    addq     $8, %rax
    decq     %rcx
    jnz  zero_y_loop

    vmovsd   %xmm0, (%r11)
    addq     $8, %r11
    decq     %r12
    jnz  zero_y_loop

done:
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size atax, .-atax
