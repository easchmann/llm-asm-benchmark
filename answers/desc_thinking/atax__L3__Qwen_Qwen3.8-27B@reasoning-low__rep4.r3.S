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
    # r8 = y, r9 = tmp

    # ========== Step 1: tmp = A * x ==========
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    testq   %r12, %r12
    jle     .Lstep1_done

    xorl    %ebx, %ebx        # i = 0
    movq    %r9, %r11         # r11 = tmp write pointer

.Lstep1_outer:
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r14, %rax, 8), %rax

    vxorps  %ymm0, %ymm0, %ymm0    # ymm0 = 0 (vector accumulator)
    vxorps  %xmm1, %xmm1, %xmm1    # xmm1 = 0 (scalar remainder accumulator)

    movq    %r13, %r10
    shrq    $2, %r10
    movq    %r15, %rdx              # rdx = x pointer

.Lstep1_inner:
    testq   %r10, %r10
    jle     .Lstep1_rem
    vmulpd  (%rax), %ymm2, %ymm2       # ymm2 = A[i*n+j .. +3]
    vmulpd  (%rdx), %ymm2, %ymm2       # ymm2 = A * x (element-wise)
    vaddpd  %ymm2, %ymm0, %ymm0        # ymm0 += A*x
    addq    $32, %rax
    addq    $32, %rdx
    decq    %r10
    jmp     .Lstep1_inner

.Lstep1_rem:
    movq    %r13, %r10
    andq    $3, %r10

.Lstep1_rem_loop:
    testq   %r10, %r10
    jle     .Lstep1_reduce
    movsd   (%rax), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rax
    addq    $8, %rdx
    decq    %r10
    jmp     .Lstep1_rem_loop

.Lstep1_reduce:
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [d2, d3]
    addpd   %xmm2, %xmm0            # xmm0 = [d0+d2, d1+d3]
    movhlps %xmm0, %xmm2            # xmm2 low = d1+d3
    addsd   %xmm2, %xmm0            # xmm0 low = d0+d1+d2+d3
    addsd   %xmm1, %xmm0            # add scalar remainder
    movsd   %xmm0, (%r11)           # tmp[i] = result
    addq    $8, %r11

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lstep1_outer

.Lstep1_done:
    # ========== Step 2: y = A^T * tmp ==========
    # y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
    # Restructured as rank-1 updates: zero y; for each i: y += tmp[i] * A[i,:]

    # Zero y (n doubles)
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r13, %r10
    shrq    $2, %r10
    movq    %r8, %rax

.Lzero4:
    testq   %r10, %r10
    jle     .Lzero_rem
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r10
    jmp     .Lzero4

.Lzero_rem:
    movq    %r13, %r10
    andq    $3, %r10

.Lzero_rem_loop:
    testq   %r10, %r10
    jle     .Lstep2_start
    vxorps  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %r10
    jmp     .Lzero_rem_loop

.Lstep2_start:
    testq   %r12, %r12
    jle     .Ldone

    xorl    %ebx, %ebx        # i = 0
    movq    %r9, %rax         # rax = tmp read pointer

.Lstep2_outer:
    movsd   (%rax), %xmm1     # t = tmp[i]
    addq    $8, %rax

    vbroadcastsd %xmm1, %ymm1   # ymm1 = [t, t, t, t]

    # r10 = &A[i*n]
    movq    %r13, %r10
    imulq   %rbx, %r10
    leaq    (%r14, %r10, 8), %r10

    # Inner loop: y[j..+3] += A[i*n+j..+3] * t
    movq    %r13, %r11
    shrq    $2, %r11
    movq    %r8, %rdx         # rdx = y pointer

.Lstep2_inner:
    testq   %r11, %r11
    jle     .Lstep2_rem
    vmulpd  (%r10), %ymm1, %ymm3   # ymm3 = A_row * t
    vmovapd (%rdx), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovapd %ymm4, (%rdx)
    addq    $32, %r10
    addq    $32, %rdx
    decq    %r11
    jmp     .Lstep2_inner

.Lstep2_rem:
    movq    %r13, %r11
    andq    $3, %r11

.Lstep2_rem_loop:
    testq   %r11, %r11
    jle     .Lstep2_next
    movsd   (%r10), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)
    addq    $8, %r10
    addq    $8, %rdx
    decq    %r11
    jmp     .Lstep2_rem_loop

.Lstep2_next:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lstep2_outer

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
