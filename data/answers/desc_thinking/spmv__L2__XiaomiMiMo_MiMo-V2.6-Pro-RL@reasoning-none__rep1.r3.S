    .text
    .globl spmv
    .type spmv, @function
spmv:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Layout: 0(rsp)=r15 8(rsp)=r14 16(rsp)=r13 24(rsp)=r12 32(rsp)=rbp
    //         40(rsp)=rbx 48(rsp)=ret 56(rsp)=y (7th arg on caller's stack)
    movq    56(%rsp), %r12              // r12 = y

    xorq    %r13, %r13                  // r13 = i = 0 (row index)

.Lrow_loop:
    cmpq    %rdi, %r13                  // i < nrows ?
    jge     .Lend

    movq    (%rdx, %r13, 8), %r10       // start = rowptr[i]
    movq    8(%rdx, %r13, 8), %r11      // end   = rowptr[i+1]
    cmpq    %r10, %r11
    jle     .Lempty_row                 // empty row (or invalid range)

    leaq    (%r8, %r10, 8), %rbx        // val ptr = val + start
    leaq    (%rcx, %r10, 8), %rbp       // col ptr = col + start
    movq    %r11, %rax
    subq    %r10, %rax                  // len = end - start

    vxorpd  %xmm0, %xmm0, %xmm0         // scalar accumulator

    cmpq    $8, %rax
    jl      .Ltail_loop                 // if len < 8 skip vector path

    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

.Lvec_loop:
    vmovdqu (%rbp), %ymm3               // col indices 0-3
    vmovdqu 32(%rbp), %ymm4             // col indices 4-7
    vmovupd (%rbx), %ymm5               // vals 0-3
    vmovupd 32(%rbx), %ymm6             // vals 4-7

    vpcmpeqq %ymm8, %ymm8, %ymm8        // mask = all ones
    vpcmpeqq %ymm9, %ymm9, %ymm9

    vpgatherqq %ymm8, (%r9, %ymm3, 8), %ymm7
    vpgatherqq %ymm9, (%r9, %ymm4, 8), %ymm10

    vmulpd  %ymm7, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1
    vmulpd  %ymm10, %ymm6, %ymm10
    vaddpd  %ymm10, %ymm2, %ymm2

    addq    $64, %rbx
    addq    $64, %rbp
    subq    $8, %rax
    cmpq    $8, %rax
    jge     .Lvec_loop

    vaddpd  %ymm1, %ymm2, %ymm1
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.Ltail_loop:
    testq   %rax, %rax
    jz      .Lfinish_row

.Lscalar_loop:
    movq    (%rbp), %r10
    vmovsd  (%rbx), %xmm1
    vmulsd  (%r9, %r10, 8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rbx
    addq    $8, %rbp
    decq    %rax
    jnz     .Lscalar_loop

.Lfinish_row:
    vmovsd  %xmm0, (%r12, %r13, 8)
    incq    %r13
    jmp     .Lrow_loop

.Lempty_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %r13, 8)
    incq    %r13
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
