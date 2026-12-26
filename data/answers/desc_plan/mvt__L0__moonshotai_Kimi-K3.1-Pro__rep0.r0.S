    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve values needed across both passes.
    movq    %rdi, %r12              # n
    movq    %r9,  %r13              # original A
    movq    %rdx, %r14              # x2
    movq    %r8,  %r15              # y_2
    leaq    0(,%rdi,8), %rbx        # matrix row stride: 8*n bytes

    movq    %rdi, %r10
    andq    $-4, %r10               # V = n rounded down to a multiple of 4

    # First pass: x1[i] += sum_j A[i*n+j] * y_1[j].
    # r9 is the current matrix row, rsi is the current x1 element.
    xorl    %r11d, %r11d            # i = 0

.Lx1_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector dot-product accumulator
    xorl    %eax, %eax              # j = 0

    cmpq    %r10, %rax
    jge     .Lx1_reduce

.Lx1_vector:
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lx1_vector

.Lx1_reduce:
    # Sum the four accumulator lanes into the low lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %r12, %rax
    jge     .Lx1_store

.Lx1_tail:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    cmpq    %r12, %rax
    jl      .Lx1_tail

.Lx1_store:
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq    $8, %rsi
    addq    %rbx, %r9
    incq    %r11
    cmpq    %r12, %r11
    jl      .Lx1_row

    # Second pass, with loops interchanged:
    # for each j, x2[i] += A[j*n+i] * y_2[j] for all i.
    movq    %r13, %r9               # reset to A
    xorl    %r11d, %r11d            # j = 0

.Lx2_row:
    vbroadcastsd (%r15,%r11,8), %ymm3
    xorl    %eax, %eax              # i = 0

    cmpq    %r10, %rax
    jge     .Lx2_tail_test

.Lx2_vector:
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)

    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lx2_vector

.Lx2_tail_test:
    cmpq    %r12, %rax
    jge     .Lx2_row_done

.Lx2_tail:
    vmovsd  (%r9,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%r14,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jl      .Lx2_tail

.Lx2_row_done:
    addq    %rbx, %r9
    incq    %r11
    cmpq    %r12, %r11
    jl      .Lx2_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
