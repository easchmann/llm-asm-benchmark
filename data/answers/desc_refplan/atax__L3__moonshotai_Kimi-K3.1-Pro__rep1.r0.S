    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n rounded down to a multiple of four.
    movq    %rsi, %r11
    andq    $-4, %r11

    # rax = row stride in bytes.
    leaq    0(,%rsi,8), %rax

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
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar

.Lrow_loop:
    # Compute tmp[i] = dot(A[i], x).
    xorl    %r10d, %r10d
    vxorpd  %ymm0, %ymm0, %ymm0

.Ldot_vector:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vector

.Ldot_reduce:
    # Add the four partial-sum lanes into xmm0's low lane.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scalar

.Ldot_done:
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm3

    # Compute y[j] += A[i][j] * tmp[i].
    xorl    %r10d, %r10d
.Lupdate_vector:
    cmpq    %r11, %r10
    jge     .Lupdate_scalar
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupdate_vector

.Lupdate_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupdate_scalar

.Lrow_done:
    addq    %rax, %rdx
    addq    $8, %r9
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
