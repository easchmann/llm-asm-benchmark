    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # rdi = n, rsi = alpha, rdx = beta
    # rcx = A, r8 = B, r9 = tmp
    # 16(%rbp) = x, 24(%rbp) = y

    push    %rbp
    movq    %rsp, %rbp

    # Load x and y pointers from stack
    movq    16(%rbp), %r11          # x
    movq    24(%rbp), %r12          # y

    # Broadcast alpha & beta to ymm registers
    vbroadcastsd %xmm0, %ymm8       # alpha in ymm8
    vbroadcastsd %xmm1, %ymm9       # beta  in ymm9

    xorq    %r10, %r10              # i = 0

.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone

    # tmp[i] = 0.0, y[i] = 0.0
    vxorpd  %ymm10, %ymm10, %ymm10
    vmovsd  %xmm10, (%r9,%r10,8)
    vmovsd  %xmm10, (%r12,%r10,8)

    xorq    %rax, %rax              # j = 0
    movq    %rdi, %rbx
    imulq   %r10, %rbx              # i*n   (row offset)

    # Accumulators (double in xmm14, xmm15)
    vxorpd  %xmm14, %xmm14, %xmm14   # tmp accumulator
    vxorpd  %xmm15, %xmm15, %xmm15   # y accumulator

.Linner:
    cmpq    %rax, %rdi
    jle     .Linner_end

    movq    %rbx, %rcx_tmp          # save i*n temporarily (we'll use rcx for A pointer)
    addq    %rax, %rcx_tmp          # i*n + j

    vmovsd  (%rcx,%rcx_tmp,8), %xmm0   # A[i*n+j]
    vmovsd  (%r8,%rcx_tmp,8), %xmm1    # B[i*n+j]

    vmovsd  (%r11,%rax,8), %xmm2       # x[j]

    vfmadd231sd %xmm0, %xmm2, %xmm14   # tmp += A*x
    vfmadd231sd %xmm1, %xmm2, %xmm15   # y   += B*x

    incq    %rax
    jmp     .Linner

.Linner_end:
    # After inner loop:
    # y[i] = alpha * tmp + beta * y_accum
    vmovsd  %xmm14, (%r9,%r10,8)    # store tmp[i]
    vmulsd  %xmm8, %xmm14, %xmm0    # alpha * tmp
    vmulsd  %xmm9, %xmm15, %xmm1    # beta * y_accum
    vaddsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%r12,%r10,8)    # store y[i]

    incq    %r10
    jmp     .Louter

.Ldone:
    leave
    ret

    .size   gesummv, .-gesummv
