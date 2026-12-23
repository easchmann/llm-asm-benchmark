    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx         # rbx = n
    movq    %rsi, %r12         # r12 = L
    movq    %rdx, %r13         # r13 = x
    movq    %rcx, %r14         # r14 = y

    vzeroupper
    xorq    %r15, %r15         # i = 0

.Louter:
    cmpq    %rbx, %r15
    jge     .Ldone

    # rax = &L[i*n]
    movq    %r15, %rax
    imulq   %rbx, %rax
    addq    %r12, %rax         # rax = row start pointer

    # len = i + 1
    leaq    1(%r15), %rcx     # rcx = len

    # n_full = len / 4
    movq    %rcx, %rdx
    shrq    $2, %rdx           # rdx = n_full

    # rem = len % 4
    movq    %rcx, %r8
    andq    $3, %r8            # r8 = rem

    # Set up SIMD dot-product loop
    vxorpd  %ymm0, %ymm0       # acc = 0
    movq    %r13, %r10         # r10 = x pointer
    leaq    (%rax, %rdx, 32), %r11  # r11 = row_start + n_full*32

.Lsimd:
    cmpq    %r11, %rax
    jge     .Lreduce
    vmovupd (%rax), %ymm1
    vmulpd  (%r10), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %r10
    jmp     .Lsimd

.Lreduce:
    # Horizontal sum of ymm0 into xmm0[0]
    # ymm0 = {a0, a1, a2, a3}; xmm0 (low) = {a0, a1}
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = {a2, a3}
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = {a0+a2, a1+a3}
    vshufpd $1, %xmm0, %xmm1, %xmm1 # xmm1 = {a1+a3, a0+a2}
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = {sum, sum}

    # Scalar remainder
    testq   %r8, %r8
    jz      .Lstore
.Lrem:
    movsd   (%rax), %xmm1
    mulsd   (%r10), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rax
    addq    $8, %r10
    decq    %r8
    jnz     .Lrem

.Lstore:
    movsd   %xmm0, (%r14, %r15, 8)

    incq    %r15
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
