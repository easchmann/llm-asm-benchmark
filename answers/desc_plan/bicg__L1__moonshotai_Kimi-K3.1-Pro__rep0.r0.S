    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load the seventh argument before changing the stack pointer.
    movq    8(%rsp), %r11           # r

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # m
    movq    %rsi, %r13              # rows remaining = n
    movq    %rdx, %r14              # current A row
    movq    %rcx, %r15              # s
    movq    %r8, %rbx               # current q element
    movq    %r9, %rbp               # p

    leaq    0(,%r12,8), %r10        # B = 8*m bytes per row
    movq    %r10, %r8
    andq    $-32, %r8               # BV = vectorized byte count

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # byte offset k

.Lzero_vector_loop:
    cmpq    %r8, %rax
    jae     .Lzero_scalar_loop
    vmovupd %ymm0, (%r15,%rax)
    addq    $32, %rax
    jmp     .Lzero_vector_loop

.Lzero_scalar_loop:
    cmpq    %r10, %rax
    jae     .Lrow_loop
    vmovsd  %xmm0, (%r15,%rax)
    addq    $8, %rax
    jmp     .Lzero_scalar_loop

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # q partial sums
    vbroadcastsd (%r11), %ymm1      # r[i] in every lane
    xorl    %eax, %eax

.Lrow_vector_loop:
    cmpq    %r8, %rax
    jae     .Lreduce_q

    vmovupd (%r14,%rax), %ymm2      # four A values
    vmovupd (%rbp,%rax), %ymm3      # four p values
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd (%r15,%rax), %ymm4
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax)

    addq    $32, %rax
    jmp     .Lrow_vector_loop

.Lreduce_q:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Lrow_scalar_loop:
    cmpq    %r10, %rax
    jae     .Lrow_finished

    vmovsd  (%r14,%rax), %xmm2
    vmovsd  (%rbp,%rax), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  (%r15,%rax), %xmm4
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax)

    addq    $8, %rax
    jmp     .Lrow_scalar_loop

.Lrow_finished:
    vmovsd  %xmm0, (%rbx)

    addq    %r10, %r14              # next A row
    addq    $8, %rbx                # next q element
    addq    $8, %r11                # next r element
    decq    %r13
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
