    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n rounded down to a multiple of four
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y[0..n-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d

.Lclear_vector:
    cmpq    %r11, %r10
    jge     .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vector

.Lclear_scalar:
    cmpq    %rsi, %r10
    jge     .Lclear_done
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar

.Lclear_done:
    # rdx points to the current row of A, r9 to tmp[i],
    # and rdi is the number of rows remaining.
.Lrow_loop:
    # Compute the dot product of the current row with x.
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %r10d, %r10d

.Ldot_vector:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vector

.Ldot_reduce:
    # Add the high two lanes to the low two lanes, then add
    # the two remaining scalar partial sums.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Ldot_scalar:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r10
    jmp     .Ldot_scalar

.Ldot_done:
    # tmp[i] = s, and prepare four copies of s for the y update.
    vmovsd  %xmm1, (%r9)
    vbroadcastsd (%r9), %ymm4
    xorl    %r10d, %r10d

.Lupdate_vector:
    cmpq    %r11, %r10
    jge     .Lupdate_scalar
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd (%r8,%r10,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupdate_vector

.Lupdate_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%r10,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupdate_scalar

.Lrow_done:
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
