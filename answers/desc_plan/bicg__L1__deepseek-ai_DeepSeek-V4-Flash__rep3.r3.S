    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack

    # Load r pointer from stack
    movq    16(%rbp), %r10          # r10 = r

    # Save original args
    movq    %rdi, %r11              # r11 = m
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # r13 = A (base)
    movq    %rcx, %r14              # r14 = s
    movq    %r8,  %r15              # r15 = q
    # p is in r9, keep it there

    # Zero s
    xorl    %eax, %eax              # index = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %rcx
    shrq    $2, %rcx                # blocks of 4
    testq   %rcx, %rcx
    jz      .Lzero_tail

.Lzero_vec:
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     .Lzero_vec

.Lzero_tail:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_done

.Lzero_scalar:
    movq    $0, (%r14,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lzero_scalar

.Lzero_done:

    # Main row loop
    xorl    %ebx, %ebx              # i = 0
.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Load r[i] and broadcast
    movsd   (%r10,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm5

    # Compute row pointer: A + i*m*8
    movq    %r13, %rdx              # rdx = A base
    movq    %rbx, %rax
    imulq   %r11, %rax              # rax = i*m
    shlq    $3, %rax                # *8
    addq    %rax, %rdx              # rdx = &A[i][0]

    # Zero q accumulator (full YMM)
    vxorpd  %ymm7, %ymm7, %ymm7

    # Vector loop: 4 columns at a time
    movq    %r11, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_tail
    xorl    %edi, %edi              # column index

.Lcol_vec:
    # A[i][j..j+3] and p[j..j+3]
    vmovupd (%rdx,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8),  %ymm2

    # q accum
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7

    # s update: r[i] * A + s
    vmulpd  %ymm5, %ymm1, %ymm4
    vmovupd (%r14,%rdi,8), %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rdi,8)

    addq    $4, %rdi
    decq    %rcx
    jnz     .Lcol_vec

.Lrow_tail:
    # Scalar remainder - accumulate q separately
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_finish
    vxorpd  %xmm8, %xmm8, %xmm8    # scalar q accumulator

.Lcol_scalar:
    movsd   (%rdx,%rdi,8), %xmm1   # A[i][j]
    movsd   (%r9,%rdi,8), %xmm2    # p[j]
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm8, %xmm8    # add to scalar accum

    # s[j] += r[i] * A[i][j]
    movsd   (%r14,%rdi,8), %xmm3   # s[j]
    mulsd   %xmm0, %xmm1           # r[i] * A
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%rdi,8)

    incq    %rdi
    decq    %rcx
    jnz     .Lcol_scalar

    # Add scalar remainder to vector accumulator
    vaddsd  %xmm8, %xmm7, %xmm7

.Lrow_finish:
    # Horizontal sum of ymm7 -> q[i]
    vextractf128 $1, %ymm7, %xmm1
    vaddpd  %xmm1, %xmm7, %xmm6    # combine halves
    vpermilpd $1, %xmm6, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)   # q[i]

    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
