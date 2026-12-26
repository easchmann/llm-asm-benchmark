.section .text
.globl atax
.type atax, @function
.align 16

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = x
    movq    %r8, %rbx         # rbx = y
    movq    %r9, %r11         # r11 = tmp (base, kept fixed)

    # ========== Step 1: tmp = A * x ==========
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xorl    %eax, %eax        # i = 0
    movq    %r11, %r10        # r10 = tmp write pointer

.Lstep1_outer:
    cmpq    %r12, %rax
    jge     .Lstep1_done

    # row pointer: A + i*n
    movq    %r13, %r8
    imulq   %rax, %r8
    leaq    (%r14, %r8, 8), %r8

    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %xmm1, %xmm1, %xmm1

    movq    %r13, %r9
    shrq    $2, %r9
    movq    %r15, %rdx

.Lstep1_inner:
    testq   %r9, %r9
    jle     .Lstep1_rem
    vmovupd (%r8), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %rdx
    decq    %r9
    jmp     .Lstep1_inner

.Lstep1_rem:
    movq    %r13, %r9
    andq    $3, %r9

.Lstep1_rem_loop:
    testq   %r9, %r9
    jle     .Lstep1_reduce
    movupd  (%r8), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %r8
    addq    $8, %rdx
    decq    %r9
    jmp     .Lstep1_rem_loop

.Lstep1_reduce:
    vextractf128 $1, %ymm0, %xmm2
    addpd   %xmm2, %xmm0
    movhlps %xmm0, %xmm2
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)
    addq    $8, %r10

    incq    %rax
    jmp     .Lstep1_outer

.Lstep1_done:
    # ========== Step 2: y = A^T * tmp ==========
    # y[j] = sum_{i=0}^{m-1} A[i][j] * tmp[i]
    # Zero y (n doubles)
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r13, %r9
    shrq    $2, %r9
    movq    %rbx, %r8

.Lzero4:
    testq   %r9, %r9
    jle     .Lzero_rem
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %r9
    jmp     .Lzero4

.Lzero_rem:
    movq    %r13, %r9
    andq    $3, %r9

.Lzero_rem_loop:
    testq   %r9, %r9
    jle     .Lstep2_start
    vxorps  %xmm0, %xmm0, %xmm0
    movupd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %r9
    jmp     .Lzero_rem_loop

.Lstep2_start:
    xorl    %eax, %eax
    movq    %r11, %r10        # r10 = tmp base (correct base pointer)

.Lstep2_outer:
    cmpq    %r12, %rax
    jge     .Ldone

    movsd   (%r10), %xmm1
    addq    $8, %r10

    vbroadcastsd %xmm1, %ymm1

    movq    %r13, %r9
    imulq   %rax, %r9
    leaq    (%r14, %r9, 8), %r9

    movq    %r13, %r8
    shrq    $2, %r8
    movq    %rbx, %rdx

.Lstep2_inner:
    testq   %r8, %r8
    jle     .Lstep2_rem
    vmovupd (%r9), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd (%rdx), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx)
    addq    $32, %r9
    addq    $32, %rdx
    decq    %r8
    jmp     .Lstep2_inner

.Lstep2_rem:
    movq    %r13, %r8
    andq    $3, %r8

.Lstep2_rem_loop:
    testq   %r8, %r8
    jle     .Lstep2_next
    movupd  (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    movupd  (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movupd  %xmm3, (%rdx)
    addq    $8, %r9
    addq    $8, %rdx
    decq    %r8
    jmp     .Lstep2_rem_loop

.Lstep2_next:
    incq    %rax
    jmp     .Lstep2_outer

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
