.text
.globl trmv
.type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r13       # r13 = n
    testq   %r13, %r13
    je      .Ldone

    movq    %rdx, %r12       # r12 = x
    xorl    %r8d, %r8d       # i = 0

.Louter:
    cmpq    %r13, %r8
    jge     .Ldone

    # r9 = &L[i * n]
    movq    %r13, %r9
    imulq   %r8, %r9
    addq    %rsi, %r9

    # count = i + 1
    leaq    1(%r8), %r14

    # r11 = &x[0]
    movq    %r12, %r11

    # Vector iterations: count / 4
    movq    %r14, %rbx
    shrq    $2, %rbx

    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

.Lvec:
    testq   %rbx, %rbx
    jz      .Lscalar
    vmovupd (%r9),   %ymm1
    vmovupd (%r11),  %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %r11
    decq    %rbx
    jmp     .Lvec

.Lscalar:
    # Remaining elements: count % 4
    movq    %r14, %rbx
    andq    $3, %rbx

    # Zero scalar accumulator in xmm4 (avoids conflict with ymm1 in reduce)
    vxorpd  %xmm4, %xmm4, %xmm4

.Lscalar_loop:
    testq   %rbx, %rbx
    jz      .Lreduce
    movsd   (%r9),   %xmm2
    movsd   (%r11),  %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm4
    addq    $8, %r9
    addq    $8, %r11
    decq    %rbx
    jmp     .Lscalar_loop

.Lreduce:
    # Reduce ymm0 = [a, b, c, d] to scalar a+b+c+d
    # vperm2f128 $0x11 swaps the two 128-bit halves
    vperm2f128 $0x11, %ymm0, %ymm0, %ymm1  # ymm1 = [c, d, a, b]
    vaddpd     %ymm1, %ymm0, %ymm0          # ymm0 = [a+c, b+d, c+a, d+b]
    movhlps    %xmm0, %xmm2                 # xmm2.L = b+d
    addsd      %xmm2, %xmm0                 # xmm0.L = a+b+c+d
    addsd      %xmm4, %xmm0                 # add scalar tail sum
    movsd      %xmm0, (%rcx, %r8, 8)

    incq    %r8
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
