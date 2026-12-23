    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and compute byte strides.
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B
    leaq    0(,%rdi,8), %rbp        # rbp = 8*m
    leaq    0(,%rsi,8), %rbx        # rbx = 8*n

    vbroadcastsd %xmm0, %ymm4       # Four copies of alpha

    xorl    %eax, %eax              # i = 0
    movq    %r15, %r8               # Address of B[i,0]
    leaq    (%r14,%rbp), %r9        # Initially A[1,0]

.Lrow_loop:
    # q = m-i-1, the number of terms in the k loop.
    movq    %r12, %r11
    subq    %rax, %r11
    decq    %r11

    movq    %r8, %rsi               # Output address within row i
    movq    %r13, %rdi
    shrq    $2, %rdi                # Number of four-column blocks
    testq   %rdi, %rdi
    jz      .Ltail_setup

.Lvector_loop:
    vmovupd (%rsi), %ymm1           # Original B[i,j:j+4]
    testq   %r11, %r11
    jz      .Lvector_scale

    movq    %r9, %rdx               # A[i+1,i]
    leaq    (%rsi,%rbx), %rcx       # B[i+1,j]
    movq    %r11, %r10

.Lvector_k_loop:
    vbroadcastsd (%rdx), %ymm2      # A[k,i]
    vmovupd (%rcx), %ymm3           # B[k,j:j+4]
    vmulpd  %ymm3, %ymm2, %ymm3     # A[k,i] * B[k,j:j+4]
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    %rbp, %rdx
    addq    %rbx, %rcx
    decq    %r10
    jnz     .Lvector_k_loop

.Lvector_scale:
    vmulpd  %ymm1, %ymm4, %ymm1     # alpha * accumulator
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rdi
    jnz     .Lvector_loop

.Ltail_setup:
    movq    %r13, %rdi
    andq    $3, %rdi                # n mod 4
    jz      .Lrow_done

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1           # Original B[i,j]
    testq   %r11, %r11
    jz      .Lscalar_scale

    movq    %r9, %rdx               # A[i+1,i]
    leaq    (%rsi,%rbx), %rcx       # B[i+1,j]
    movq    %r11, %r10

.Lscalar_k_loop:
    vmovsd  (%rdx), %xmm2           # A[k,i]
    vmovsd  (%rcx), %xmm3           # B[k,j]
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    %rbp, %rdx
    addq    %rbx, %rcx
    decq    %r10
    jnz     .Lscalar_k_loop

.Lscalar_scale:
    vmulsd  %xmm1, %xmm0, %xmm1     # alpha * accumulator
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lrow_done:
    incq    %rax
    addq    %rbx, %r8               # Next row of B
    leaq    8(%r9,%rbp), %r9        # Next row's initial A address
    cmpq    %r12, %rax
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
