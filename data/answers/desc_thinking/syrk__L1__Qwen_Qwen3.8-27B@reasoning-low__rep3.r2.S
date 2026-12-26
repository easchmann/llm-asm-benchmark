    .globl syrk
    .type syrk, @function
    .size syrk, .-syrk

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    movq  %rdi, %r15        # r15 = n
    movq  %rsi, %r12        # r12 = m
    movsd %xmm0, %xmm10     # alpha
    movsd %xmm1, %xmm11     # beta
    movq  %rdx, %r13        # C
    movq  %rcx, %r14        # A

    xorl  %r8d, %r8d        # i = 0
.i_loop:
    cmpq  %r15, %r8
    jge   .done

    # rax = &A[i][0]  =  A + i*m*8
    movq  %r8, %rax
    imulq %r12, %rax
    leaq  (%r14, %rax, 8), %rax

    xorl  %r9d, %r9d        # j = 0
.j_loop:
    cmpq  %r8, %r9
    jg    .next_i

    # rcx = &A[j][0]  =  A + j*m*8
    movq  %r9, %rcx
    imulq %r12, %rcx
    leaq  (%r14, %rcx, 8), %rcx

    # ---- dot product of A[i] and A[j], length m ----
    movq  %rax, %r10        # r10 = pointer into A[i] row
    movq  %rcx, %rbx        # rbx = pointer into A[j] row

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # r11 = m / 16 (number of 16-element groups)
    movq  %r12, %r11
    shrq  $4, %r11
    # rax = m % 16 (remainder elements)
    movq  %r12, %rax
    andq  $15, %rax

    testq %r11, %r11
    jle   .rem_start
.avx_loop:
    vmovupd   (%r10),   %ymm4
    vmovupd   (%rbx),   %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd   32(%r10), %ymm4
    vmovupd   32(%rbx), %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd   64(%r10), %ymm4
    vmovupd   64(%rbx), %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd   96(%r10), %ymm4
    vmovupd   96(%rbx), %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq  $128, %r10
    addq  $128, %rbx
    decq  %r11
    jne   .avx_loop
    jmp   .rem_start

.rem_start:
    vpxor   %xmm4, %xmm4, %xmm4   # scalar remainder accumulator = 0
    testq %rax, %rax
    jle   .reduce
.rem_loop:
    movsd  (%r10), %xmm5
    movsd  (%rbx), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    addq   $8, %r10
    addq   $8, %rbx
    decq   %rax
    jne    .rem_loop

.reduce:
    # Combine 4 ymm accumulators element-wise
    vaddpd    %ymm1, %ymm0, %ymm0
    vaddpd    %ymm3, %ymm2, %ymm2
    vaddpd    %ymm2, %ymm0, %ymm0
    # Horizontal reduction: 4 lanes -> 1 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vshufpd     $1, %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    # Add scalar remainder
    vaddsd      %xmm4, %xmm0, %xmm0
    # xmm0[0] now holds the full dot product

    # ---- C[i][j] = beta * C[i][j] + alpha * dot ----
    # &C[i][j] = C + (i*n + j) * 8
    movq  %r15, %rax
    imulq %r8, %rax
    addq  %r9, %rax
    leaq  (%r13, %rax, 8), %rax

    movsd  (%rax), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1      # beta * C[i][j]
    vmulsd %xmm10, %xmm0, %xmm4      # alpha * dot
    vaddsd %xmm4, %xmm1, %xmm1       # beta*C + alpha*dot
    movsd  %xmm1, (%rax)

    incq %r9
    jmp  .j_loop
.next_i:
    incq %r8
    jmp  .i_loop
.done:
    popq  %r11
    popq  %r10
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
