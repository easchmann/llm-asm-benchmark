.section .text
.globl atax
.type atax, @function
.align 16

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = x
    movq    %r8, %r10         # r10 = y
    movq    %r9, %r11         # r11 = tmp

    # ========== Step 1: tmp = A * x ==========
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xorl    %ebx, %ebx        # i = 0

.Lstep1_outer:
    cmpq    %r12, %rbx
    jge     .Lstep1_done

    # row pointer: A + i*n
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r14, %rax, 8), %rax

    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %xmm1, %xmm1, %xmm1

    movq    %r13, %r8
    shrq    $2, %r8
    movq    %r15, %rdx

.Lstep1_inner:
    testq   %r8, %r8
    jle     .Lstep1_rem
    vmovupd (%rax), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rdx
    decq    %r8
    jmp     .Lstep1_inner

.Lstep1_rem:
    movq    %r13, %r8
    andq    $3, %r8

.Lstep1_rem_loop:
    testq   %r8, %r8
    jle     .Lstep1_reduce
    movupd  (%rax), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rax
    addq    $8, %rdx
    decq    %r8
    jmp     .Lstep1_rem_loop

.Lstep1_reduce:
    vextractf128 $1, %ymm0, %xmm2
    addpd   %xmm2, %xmm0
    movhlps %xmm0, %xmm2
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)
    addq    $8, %r11

    incq    %rbx
    jmp     .Lstep1_outer

.Lstep1_done:
    # ========== Step 2: y = A^T * tmp ==========
    # Zero y (n doubles)
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r13, %r8
    shrq    $2, %r8
    movq    %r10, %rax

.Lzero4:
    testq   %r8, %r8
    jle     .Lzero_rem
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r8
    jmp     .Lzero4

.Lzero_rem:
    movq    %r13, %r8
    andq    $3, %r8

.Lzero_rem_loop:
    testq   %r8, %r8
    jle     .Lstep2_start
    vxorps  %xmm0, %xmm0, %xmm0
    movupd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r8
    jmp     .Lzero_rem_loop

.Lstep2_start:
    xorl    %ebx, %ebx
    movq    %r11, %rax

.Lstep2_outer:
    cmpq    %r12, %rbx
    jge     .Ldone

    movsd   (%rax), %xmm1
    addq    $8, %rax

    vbroadcastsd %xmm1, %ymm1

    movq    %r13, %r8
    imulq   %rbx, %r8
    leaq    (%r14, %r8, 8), %r8

    movq    %r13, %r9
    shrq    $2, %r9
    movq    %r10, %rdx

.Lstep2_inner:
    testq   %r9, %r9
    jle     .Lstep2_rem
    vmovupd (%r8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd (%rdx), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx)
    addq    $32, %r8
    addq    $32, %rdx
    decq    %r9
    jmp     .Lstep2_inner

.Lstep2_rem:
    movq    %r13, %r9
    andq    $3, %r9

.Lstep2_rem_loop:
    testq   %r9, %r9
    jle     .Lstep2_next
    movupd  (%r8), %xmm2
    mulsd   %xmm1, %xmm2
    movupd  (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movupd  %xmm3, (%rdx)
    addq    $8, %r8
    addq    $8, %rdx
    decq    %r9
    jmp     .Lstep2_rem_loop

.Lstep2_next:
    incq    %rbx
    jmp     .Lstep2_outer

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
