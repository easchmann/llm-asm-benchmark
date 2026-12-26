    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Fetch the seventh argument before modifying the stack pointer.
    movq    8(%rsp), %r10           # y

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %r10, %rbx              # current y pointer
    movq    %rdi, %r15              # rows remaining

.Lrow_loop:
    movq    0(%rdx), %r11           # start = rowptr[i]
    movq    8(%rdx), %rax           # end   = rowptr[i+1]

    movq    %rax, %r14
    subq    %r11, %r14              # nonzeros remaining in this row

    leaq    (%rcx,%r11,8), %r12     # &col[start]
    leaq    (%r8,%r11,8), %r13      # &val[start]

    vxorpd  %ymm0, %ymm0, %ymm0     # four-lane accumulator

    cmpq    $4, %r14
    jl      .Lreduce

.Lvector_loop:
    vmovupd (%r13), %ymm1           # four matrix values
    vmovdqu (%r12), %ymm3           # four 64-bit column indices

    vpcmpeqd %ymm4, %ymm4, %ymm4     # enable all gather lanes
    vxorpd  %ymm2, %ymm2, %ymm2
    vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm2

    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14

    cmpq    $4, %r14
    jge     .Lvector_loop

.Lreduce:
    # Sum the four accumulator lanes into xmm0[63:0].
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %r14, %r14
    jz      .Lstore

.Lscalar_tail:
    movq    (%r12), %rax
    vmovsd  (%r13), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rbx)

    addq    $8, %rdx                # advance to the next rowptr entry
    addq    $8, %rbx
    decq    %r15
    jnz     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
