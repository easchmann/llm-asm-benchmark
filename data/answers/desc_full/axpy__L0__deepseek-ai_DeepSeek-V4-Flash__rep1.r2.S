    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast a from xmm0 to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Main vector loop - process 4 elements at a time
    xorq    %rax, %rax           # i = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx             # vector_count = n / 4
    testq   %rcx, %rcx
    je      .L_tail

.L_loop:
    vmovupd (%rsi,%rax,8), %ymm1   # load 4 x[i]
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 y[i]
    vfmadd231pd %ymm0, %ymm1, %ymm2 # y[i] = a*x[i] + y[i]
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jne     .L_loop

.L_tail:
    movq    %rdi, %rcx
    andq    $3, %rcx              # remainder = n % 4
    testq   %rcx, %rcx
    je      .L_done

    # Scalar loop for remaining elements
    leaq    (%rsi,%rax,8), %r8    # x + i*8
    leaq    (%rdx,%rax,8), %r9    # y + i*8
    xorl    %r10d, %r10d          # j = 0
.L_scalar_loop:
    movsd   (%r8,%r10,8), %xmm1
    mulsd   %xmm0, %xmm1          # a*x[i]
    addsd   (%r9,%r10,8), %xmm1   # + y[i]
    movsd   %xmm1, (%r9,%r10,8)
    incq    %r10
    cmpq    %rcx, %r10
    jne     .L_scalar_loop

.L_done:
    vzeroupper
    ret
    .size axpy, .-axpy
