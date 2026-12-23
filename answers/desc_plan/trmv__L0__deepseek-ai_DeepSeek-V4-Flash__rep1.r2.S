.globl trmv
.text
trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=n, rsi=L, rdx=x, rcx=y
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r15          # r15 = L base
    movq    %rdx, %r12          # r12 = x base
    movq    %rcx, %r13          # r13 = y base

    xorq    %r9, %r9            # r9 = i (0..n-1)

.L_outer_loop:
    cmpq    %r14, %r9
    jge     .L_done

    # row length = i+1
    leaq    1(%r9), %r8         # r8 = inner loop count (i+1)

    # compute row pointer: L + i*n*8
    movq    %r9, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r10  # r10 = current row of L

    movq    %r12, %r11          # r11 = x pointer

    # zero accumulator (scalar part)
    vxorpd  %xmm4, %xmm4, %xmm4

    # vector loop: process 4 doubles at a time
    cmpq    $4, %r8
    jb      .L_scalar_begin

    # zero vector accumulator
    vxorpd  %ymm5, %ymm5, %ymm5

.L_vector_loop:
    vmovupd (%r10), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .L_vector_loop

    # reduce vector accumulator to scalar: add all 4 lanes
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm0   # xmm0 = lower 2 + upper 2
    vmovddup %xmm0, %xmm1         # duplicate low double
    vaddsd  %xmm1, %xmm0, %xmm4   # xmm4 = total after horizontal reduce
    # after this, xmm4 has the sum of 4 doubles

.L_scalar_begin:
    # handle remaining 0-3 elements
    testq   %r8, %r8
    jz      .L_store_result

.L_scalar_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jnz     .L_scalar_loop

.L_store_result:
    # store y[i] = xmm4 (low double)
    movq    %r9, %rax
    shlq    $3, %rax
    vmovsd  %xmm4, (%r13, %rax)

    incq    %r9
    jmp     .L_outer_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
