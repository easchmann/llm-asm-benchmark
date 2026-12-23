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

    xorl    %r8d, %r8d       # i = 0
    movq    %rdx, %r12       # r12 = x base pointer

.Louter:
    cmpq    %r13, %r8
    jge     .Ldone

    # r9 = &L[i * n]
    movq    %r13, %r9
    imulq   %r8, %r9
    addq    %rsi, %r9

    # r14 = i + 1 (number of elements in this row segment)
    leaq    1(%r8), %r14

    # r11 = x (always starts at x[0])
    movq    %r12, %r11

    # Number of 4-wide AVX chunks
    movq    %r14, %rbx
    shrq    $2, %rbx

    vpxor   %ymm0, %ymm0, %ymm0   # vector accumulator = 0

.Lbody:
    testq   %rbx, %rbx
    jz      .Ltail
    vmovupd 0(%r9),   %ymm1
    vmovupd 0(%r11),  %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %r11
    decq    %rbx
    jmp     .Lbody

.Ltail:
    # Scalar remainder (0-3 elements)
    movq    %r14, %rbx
    andq    $3, %rbx
    vpxor   %xmm1, %xmm1, %xmm1

.Ltail_loop:
    testq   %rbx, %rbx
    jz      .Lreduce
    movsd   0(%r9),   %xmm2
    movsd   0(%r11),  %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %r9
    addq    $8, %r11
    decq    %rbx
    jmp     .Ltail_loop

.Lreduce:
    # Horizontal reduction of ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [s2, s3]
    addpd        %xmm0, %xmm2       # xmm2 = [s0+s2, s1+s3]
    movhlps      %xmm2, %xmm3       # xmm3.L = s1+s3
    addsd        %xmm3, %xmm2       # xmm2.L = s0+s1+s2+s3
    addsd        %xmm1, %xmm2       # add scalar tail sum

    # Store y[i]
    movsd   %xmm2, (%rcx, %r8, 8)

    incq    %r8
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
