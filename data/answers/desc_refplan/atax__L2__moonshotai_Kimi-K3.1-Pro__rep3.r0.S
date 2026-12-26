    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n rounded down to a multiple of four.
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y, including the vector tail.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Lclear_vector_test:
    cmpq    %r11, %r10
    jge     .Lclear_scalar_test
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vector_test

.Lclear_scalar_test:
    cmpq    %rsi, %r10
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar_test

    # Each iteration handles one row of A.
.Lrow_loop:
    # Compute the dot product A[i,:] * x in four vector lanes.
    xorl    %r10d, %r10d
    vxorpd  %ymm0, %ymm0, %ymm0

.Ldot_vector_test:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vector_test

.Ldot_reduce:
    # Reduce the four partial sums to the low lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar_test:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scalar_test

.Ldot_done:
    # tmp[i] = s, and broadcast s for the y update.
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm2

    # y[j] += A[i,j] * s.
    xorl    %r10d, %r10d
.Lupdate_vector_test:
    cmpq    %r11, %r10
    jge     .Lupdate_scalar_test
    vmovupd (%rdx,%r10,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r8,%r10,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupdate_vector_test

.Lupdate_scalar_test:
    cmpq    %rsi, %r10
    jge     .Lrow_done
    vmovsd  (%rdx,%r10,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupdate_scalar_test

.Lrow_done:
    # Advance to the next row and its tmp element.
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
