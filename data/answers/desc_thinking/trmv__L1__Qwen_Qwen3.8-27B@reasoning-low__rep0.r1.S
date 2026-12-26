    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              # maintain 16-byte stack alignment

    movq    %rdi, %r12            # r12 = n
    movq    %rsi, %r13            # r13 = L
    movq    %rdx, %r14            # r14 = x
    movq    %rcx, %r15            # r15 = y (write pointer)

    xorl    %r8d, %r8d            # r8 = i = 0

.outer:
    # Compute pointer to start of row i: &L[i*n]
    movq    %r12, %rax
    imulq   %r8, %rax             # rax = i * n
    leaq    (%r13, %rax, 8), %rbx # rbx = &L[i][0]

    # r9 = i + 1 (number of terms in this dot product)
    leaq    1(%r8), %r9

    # r10 = vec_count = (i+1) & ~3
    movq    %r9, %r10
    andq    $-4, %r10

    # r11 = rem = (i+1) & 3
    movq    %r9, %r11
    andq    $3, %r11

    # Zero the 256-bit accumulator
    vxorps  %ymm0, %ymm0, %ymm0

    # Set up pointers for the dot product
    movq    %rbx, %rax            # rax = &L[i][0]
    movq    %r14, %rcx            # rcx = &x[0]

    # Vector loop: process r10/4 groups of 4 doubles
    shrq    $2, %r10

.vec_loop:
    vmovupd (%rax), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r10
    jnz     .vec_loop

    # Horizontal reduction: sum 4 doubles in ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    vshufpd    $1, %xmm0, %xmm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0

    # Scalar remainder
    testq   %r11, %r11
    jz      .store

.scalar_loop:
    movsd   (%rax), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r11
    jnz     .scalar_loop

.store:
    movsd   %xmm0, (%r15)
    addq    $8, %r15
    incq    %r8
    cmpq    %r12, %r8
    jl      .outer

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size trmv, .-trmv
