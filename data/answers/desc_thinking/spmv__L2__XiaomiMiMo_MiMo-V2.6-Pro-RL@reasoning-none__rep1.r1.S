    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    // Stack layout:
    // 0(%rsp) = rbx
    // 8(%rsp) = r12
    // 16(%rsp) = r13
    // 24(%rsp) = r14
    // 32(%rsp) = return address
    // 40(%rsp) = y (first stack argument)

    movq    40(%rsp), %r12      // %r12 = y
    xorq    %rbx, %rbx          // %rbx = i = 0

.Lrow_loop:
    cmpq    %rdi, %rbx
    jge     .Lend

    movq    (%rdx, %rbx, 8), %r10       // start = rowptr[i]
    movq    8(%rdx, %rbx, 8), %r11      // end   = rowptr[i+1]
    cmpq    %r10, %r11
    jle     .Lempty_row

    leaq    (%r8, %r10, 8), %r13        // %r13 = val ptr
    leaq    (%rcx, %r10, 8), %r14       // %r14 = col ptr
    movq    %r11, %rax
    subq    %r10, %rax                  // %rax = len
    movq    %rcx, %r15                  // save col base ptr

    vzeroupper

    // Initialize scalar accumulator
    vxorpd  %xmm0, %xmm0, %xmm0

    cmpq    $4, %rax
    jl      .Lprocess_tail

    // Initialize vector accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.Lvec_loop:
    vmovdqu (%r14), %ymm4               // indices
    vmovupd (%r13), %ymm5               // values

    vpcmpeqq %ymm6, %ymm6, %ymm6        // mask = all ones
    vpgatherqq %ymm6, (%r9, %ymm4, 8), %ymm7   // x[col]
    vmulpd  %ymm7, %ymm5, %ymm7         // val * x[col]
    vaddpd  %ymm7, %ymm1, %ymm1

    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvec_loop

    // Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.Lprocess_tail:
    testq   %rax, %rax
    jz      .Lfinish_row

.Lscalar_loop:
    movq    (%r14), %rcx
    movsd   (%r13), %xmm1
    vmulsd  (%r9, %rcx, 8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jnz     .Lscalar_loop

.Lfinish_row:
    vmovsd  %xmm0, (%r12, %rbx, 8)
    jmp     .Lnext_row

.Lempty_row:
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rbx, 8)

.Lnext_row:
    incq    %rbx
    jmp     .Lrow_loop

.Lend:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
