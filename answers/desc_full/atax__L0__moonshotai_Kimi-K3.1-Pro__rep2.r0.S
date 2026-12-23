    .text
    .globl atax
    .type atax, @function
atax:
    # r10 = n rounded down to a multiple of 4
    # r11 = n rounded down to a multiple of 16
    movq    %rsi, %r10
    andq    $-4, %r10
    movq    %rsi, %r11
    andq    $-16, %r11

    # y[0:n] = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lzero_vec4:
    cmpq    %r10, %rax
    jae     .Lzero_scalar
    vmovups %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec4

.Lzero_scalar:
    cmpq    %rsi, %rax
    jae     .Lrow_loop
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar

    .p2align 4
.Lrow_loop:
    # Compute tmp[i] = dot(A[i,:], x), using four vector accumulators.
    xorl    %eax, %eax
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

.Ldot_vec16:
    cmpq    %r11, %rax
    jae     .Ldot_vec4

    vmovups 0(%rdx,%rax,8), %ymm5
    vmulpd  0(%rcx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovups 32(%rdx,%rax,8), %ymm5
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovups 64(%rdx,%rax,8), %ymm5
    vmulpd  64(%rcx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    vmovups 96(%rdx,%rax,8), %ymm5
    vmulpd  96(%rcx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $16, %rax
    jmp     .Ldot_vec16

.Ldot_vec4:
    cmpq    %r10, %rax
    jae     .Ldot_reduce
    vmovups (%rdx,%rax,8), %ymm5
    vmulpd  (%rcx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Ldot_vec4

.Ldot_reduce:
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Ldot_scalar:
    cmpq    %rsi, %rax
    jae     .Ldot_done
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ldot_scalar

.Ldot_done:
    # Save tmp[i] and broadcast it for the y update.
    vmovsd  %xmm1, (%r9)
    vbroadcastsd (%r9), %ymm0
    addq    $8, %r9

    # y[j] += A[i,j] * tmp[i]
    xorl    %eax, %eax

.Lupdate_vec16:
    cmpq    %r11, %rax
    jae     .Lupdate_vec4

    vmulpd  0(%rdx,%rax,8), %ymm0, %ymm1
    vaddpd  0(%r8,%rax,8), %ymm1, %ymm1
    vmovups %ymm1, 0(%r8,%rax,8)

    vmulpd  32(%rdx,%rax,8), %ymm0, %ymm2
    vaddpd  32(%r8,%rax,8), %ymm2, %ymm2
    vmovups %ymm2, 32(%r8,%rax,8)

    vmulpd  64(%rdx,%rax,8), %ymm0, %ymm3
    vaddpd  64(%r8,%rax,8), %ymm3, %ymm3
    vmovups %ymm3, 64(%r8,%rax,8)

    vmulpd  96(%rdx,%rax,8), %ymm0, %ymm4
    vaddpd  96(%r8,%rax,8), %ymm4, %ymm4
    vmovups %ymm4, 96(%r8,%rax,8)

    addq    $16, %rax
    jmp     .Lupdate_vec16

.Lupdate_vec4:
    cmpq    %r10, %rax
    jae     .Lupdate_scalar
    vmulpd  (%rdx,%rax,8), %ymm0, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovups %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lupdate_vec4

.Lupdate_scalar:
    cmpq    %rsi, %rax
    jae     .Lrow_done
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupdate_scalar

.Lrow_done:
    # Advance to the next row of A.
    leaq    (%rdx,%rsi,8), %rdx
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
