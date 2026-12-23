    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp
    # r8 = x, r9 = y

    # Broadcast alpha & beta to ymm registers
    vbroadcastsd %xmm0, %ymm8       # alpha in ymm8
    vbroadcastsd %xmm1, %ymm9       # beta  in ymm9

    xorq    %r10, %r10              # i = 0

.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone

    # Accumulators (double in xmm14, xmm15)
    vxorpd  %xmm14, %xmm14, %xmm14   # tmp accumulator
    vxorpd  %xmm15, %xmm15, %xmm15   # y accumulator

    xorq    %rax, %rax              # j = 0
    movq    %rdi, %r11
    imulq   %r10, %r11              # i*n   (row offset)

.Linner:
    cmpq    %rdi, %rax
    jge     .Linner_end

    # Compute index i*n + j without clobbering r11
    movq    %r11, %r12              # save i*n in r12 (caller-saved)
    addq    %rax, %r12              # i*n + j

    vmovsd  (%rsi,%r12,8), %xmm0    # A[i*n+j]
    vmovsd  (%rdx,%r12,8), %xmm1    # B[i*n+j]
    vmovsd  (%r8,%rax,8), %xmm2     # x[j]

    vfmadd231sd %xmm0, %xmm2, %xmm14 # tmp += A*x
    vfmadd231sd %xmm1, %xmm2, %xmm15 # y   += B*x

    incq    %rax
    jmp     .Linner

.Linner_end:
    # tmp[i] = tmp accumulator
    vmovsd  %xmm14, (%rcx,%r10,8)
    
    # y[i] = alpha * tmp + beta * y_accum
    vmulsd  %xmm8, %xmm14, %xmm0    # alpha * tmp
    vmulsd  %xmm9, %xmm15, %xmm1    # beta * y_accum
    vaddsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # store y[i]

    incq    %r10
    jmp     .Louter

.Ldone:
    ret

    .size   gesummv, .-gesummv
