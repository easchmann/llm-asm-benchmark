    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          # m
    movq    %rsi, %rbx          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # x
    movq    %r8,  %r14          # y
    movq    %r9,  %r15          # tmp

    # tmp[i] = dot(A[i, :], x)
    movq    %r12, %r10          # current matrix row
    xorl    %r11d, %r11d        # i = 0

.Ltmp_row:
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator
    xorl    %eax, %eax          # j = 0
    movq    %rbx, %rcx
    andq    $-4, %rcx           # largest multiple of 4 <= n
    testq   %rcx, %rcx
    je      .Ltmp_reduce

.Ltmp_vector:
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Ltmp_vector

.Ltmp_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rbx, %rax
    jae     .Ltmp_store

.Ltmp_tail:
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%r13,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Ltmp_tail

.Ltmp_store:
    vmovsd  %xmm0, (%r15,%r11,8)
    leaq    (%r10,%rbx,8), %r10
    incq    %r11
    cmpq    %rbp, %r11
    jb      .Ltmp_row

    # y must not retain its undefined initial contents.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %rbx, %rcx
    andq    $-4, %rcx
    testq   %rcx, %rcx
    je      .Ly_zero_tail_test

.Ly_zero_vector:
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Ly_zero_vector

.Ly_zero_tail_test:
    cmpq    %rbx, %rax
    jae     .Ly_zero_done

.Ly_zero_tail:
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Ly_zero_tail

.Ly_zero_done:
    # y += A[i, :] * tmp[i], for every row i.
    movq    %r12, %r10
    xorl    %r11d, %r11d

.Lat_row:
    vbroadcastsd (%r15,%r11,8), %ymm2
    xorl    %eax, %eax
    movq    %rbx, %rcx
    andq    $-4, %rcx
    testq   %rcx, %rcx
    je      .Lat_tail_test

.Lat_vector:
    vmovupd (%r10,%rax,8), %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lat_vector

.Lat_tail_test:
    cmpq    %rbx, %rax
    jae     .Lat_next_row

.Lat_tail:
    vmovsd  (%r10,%rax,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lat_tail

.Lat_next_row:
    leaq    (%r10,%rbx,8), %r10
    incq    %r11
    cmpq    %rbp, %r11
    jb      .Lat_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
