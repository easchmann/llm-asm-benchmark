.text
.globl trmv
.type trmv, @function

trmv:
    # System V AMD64 ABI:
    #   rdi = n (long)
    #   rsi = L (const double *)
    #   rdx = x (const double *)
    #   rcx = y (double *)

    movq   %rdi, %r10          # r10 = n
    testq  %r10, %r10
    je     .Ldone

    xorl   %r8d, %r8d          # i = 0

.Louter:
    cmpq   %r10, %r8
    jge    .Ldone

    # r9 = &L[i * n]
    movq   %r10, %r9
    imulq  %r8, %r9
    addq   %rsi, %r9

    # r12 = i + 1  (number of elements in this row segment)
    leaq   1(%r8), %r12

    # r11 = x  (always starts at x[0])
    movq   %rdx, %r11

    # Number of 4-wide AVX chunks
    movq   %r12, %r14
    shrq   $2, %r14

    vpxor  %ymm0, %ymm0, %ymm0  # vector accumulator

.Lbody:
    testq  %r14, %r14
    jz     .Ltail
    vmovupd  0(%r9),  %ymm1
    vmovupd  0(%r11), %ymm2
    vmulpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    addq     $32, %r9
    addq     $32, %r11
    decq     %r14
    jmp      .Lbody

.Ltail:
    # Scalar remainder (0-3 elements)
    movq   %r12, %r14
    andq   $3, %r14
    vpxor  %xmm1, %xmm1, %xmm1

.Ltail_loop:
    testq  %r14, %r14
    jz     .Lreduce
    movsd  0(%r9),  %xmm2
    movsd  0(%r11), %xmm3
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1
    addq   $8, %r9
    addq   $8, %r11
    decq   %r14
    jmp    .Ltail_loop

.Lreduce:
    # Horizontal reduction of ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [s2, s3]
    addpd        %xmm0, %xmm2       # xmm2 = [s0+s2, s1+s3]
    movhlps      %xmm2, %xmm3       # xmm3 = [s1+s3, s1+s3]
    addsd        %xmm3, %xmm2       # xmm2.L = s0+s1+s2+s3
    addsd        %xmm1, %xmm2       # add scalar tail

    # Store y[i]
    movsd  %xmm2, (%rcx, %r8, 8)

    incq   %r8
    jmp    .Louter

.Ldone:
    ret

.size trmv, .-trmv
