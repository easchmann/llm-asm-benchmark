.file   "syrk.s"
.text
.globl  syrk
.type   syrk, @function
.code64

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movq    %rdx, %r14      # r14 = C
    movq    %rcx, %rbx      # rbx = A
    # %xmm0 = alpha, %xmm1 = beta

    xorl    %r15d, %r15d    # i = 0
.loop_i:
    # %rax = &A[i][0] = A + i*m*8
    movq    %r15, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    leaq    (%rbx, %rax, 1), %rax

    # %rdx = &C[i][0] = C + i*n*8
    movq    %r15, %rdx
    imulq   %r12, %rdx
    salq    $3, %rdx
    leaq    (%r14, %rdx, 1), %rdx

    xorl    %r8d, %r8d      # j = 0
.loop_j:
    # %r9 = &A[j][0] = A + j*m*8
    movq    %r8, %r9
    imulq   %r13, %r9
    salq    $3, %r9
    leaq    (%rbx, %r9, 1), %r9

    # Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm5, %ymm5, %ymm5
    movq    %rax, %rcx      # %rcx = &A[i][0]
    movq    %r9, %r10       # %r10 = &A[j][0]

    # Main loop: 16 elements per iteration (two 256-bit groups)
    movq    %r13, %r11
    shrq    $4, %r11
.vloop:
    vmovupd (%rcx), %ymm3
    vmovupd (%r10), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $64, %rcx
    addq    $64, %r10

    vmovupd (%rcx), %ymm3
    vmovupd (%r10), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    addq    $64, %rcx
    addq    $64, %r10

    decq    %r11
    jnz     .vloop
    vaddpd  %ymm5, %ymm2, %ymm2

    # Horizontal sum of %ymm2 -> %xmm4
    vextractf128 $1, %ymm2, %xmm3
    vextractf128 $0, %ymm2, %xmm4
    vaddpd  %xmm3, %xmm4, %xmm4    # xmm4 = [a+b, c+d]
    movhlpd %xmm4, %xmm3           # xmm3[low] = xmm4[high] = c+d
    addsd   %xmm3, %xmm4           # xmm4[low] = (a+b) + (c+d)

    # Tail: handle m % 16 remaining elements as scalar
    movq    %r13, %r11
    andl    $15, %r11d
    testl   %r11d, %r11d
    jz      .reduce
    xorpd   %xmm6, %xmm6
.tail_loop:
    movsd   (%rcx), %xmm3
    mulsd   (%r10), %xmm3          # xmm3 = xmm3 * A[j][k]
    addsd   %xmm3, %xmm6           # xmm6 += xmm3
    addq    $8, %rcx
    addq    $8, %r10
    decl    %r11d
    jnz     .tail_loop
    addsd   %xmm6, %xmm4           # xmm4 += xmm6

.reduce:
    # C[i][j] = alpha * dot + beta * C[i][j]
    movq    %r8, %r11
    salq    $3, %r11
    leaq    (%rdx, %r11, 1), %r11
    movsd   (%r11), %xmm5
    mulsd   %xmm1, %xmm5           # xmm5 = C[i][j] * beta
    mulsd   %xmm0, %xmm4           # xmm4 = dot * alpha
    addsd   %xmm4, %xmm5           # xmm5 = beta*C + alpha*dot
    movsd   %xmm5, (%r11)

    incq    %r8
    cmpq    %r15, %r8
    jle     .loop_j

    incq    %r15
    cmpq    %r12, %r15
    jl      .loop_i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
