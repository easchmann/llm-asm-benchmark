    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers we will use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y

    movq    %rdi, %r10          # r10 = n
    leaq    0(,%r10,8), %r11    # r11 = n * 8 (row stride in bytes)

    movq    %rsi, %r12          # r12 = current A row pointer
    movq    %rdx, %r13          # r13 = current B row pointer
    movq    %r8,  %r14          # r14 = x base
    movq    %r9,  %r15          # r15 = current y pointer

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha replicated
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta replicated

    xorl    %r8d, %r8d          # i = 0 (row loop counter)
.Lrow_loop:
    cmpq    %r10, %r8
    jge     .Ldone

    # Prepare vector loop count: number of columns processed with 4-wide vectors
    movq    %r10, %rcx
    andq    $-4, %rcx           # rcx = n - (n % 4), vector_count

    vxorpd  %ymm4, %ymm4, %ymm4 # accumulator = 0
    xorl    %r9d, %r9d          # j = 0

.Lvector_loop:
    cmpq    %rcx, %r9
    jge     .Lvector_done

    vmovupd (%r12,%r9,8), %ymm5   # load A[i,j:j+3]
    vmovupd (%r13,%r9,8), %ymm6   # load B[i,j:j+3]

    vmulpd  %ymm2, %ymm5, %ymm5   # alpha * A
    vmulpd  %ymm3, %ymm6, %ymm6   # beta * B
    vaddpd  %ymm5, %ymm6, %ymm5   # alpha*A + beta*B

    vmovupd (%r14,%r9,8), %ymm7   # load x[j:j+3]
    vmulpd  %ymm5, %ymm7, %ymm5   # (alpha*A + beta*B) * x

    vaddpd  %ymm4, %ymm5, %ymm4   # accumulate

    addq    $4, %r9
    jmp     .Lvector_loop

.Lvector_done:
    # Process remaining elements one by one (remainder)
.Lscalar_loop:
    cmpq    %r10, %r9
    jge     .Lscalar_done

    vmovsd  (%r12,%r9,8), %xmm5   # A[i,j]
    vmovsd  (%r13,%r9,8), %xmm6   # B[i,j]
    vmulsd  %xmm0, %xmm5, %xmm5   # alpha * A
    vmulsd  %xmm1, %xmm6, %xmm6   # beta * B
    vaddsd  %xmm5, %xmm6, %xmm5   # alpha*A + beta*B

    vmovsd  (%r14,%r9,8), %xmm7   # x[j]
    vmulsd  %xmm5, %xmm7, %xmm5   # (alpha*A + beta*B) * x
    vaddsd  %xmm5, %xmm4, %xmm4   # accumulate into low lane of ymm4

    addq    $1, %r9
    jmp     .Lscalar_loop

.Lscalar_done:
    # Reduce ymm4 to a single scalar and store to y[i]
    vextractf128 $1, %ymm4, %xmm5 # xmm5 = high 128 bits of ymm4
    vaddpd  %xmm4, %xmm5, %xmm5   # xmm5 = low128 + high128 (two doubles)
    vunpckhpd %xmm5, %xmm5, %xmm6 # xmm6 = high double of xmm5
    vaddsd  %xmm5, %xmm6, %xmm5   # xmm5[0] = total sum
    vmovsd  %xmm5, (%r15)         # y[i] = sum

    # Advance to next row
    addq    %r11, %r12            # A += n*8
    addq    %r11, %r13            # B += n*8
    addq    $8, %r15              # y += 1

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size gesummv, .-gesummv
