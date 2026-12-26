    .text
    .globl  atax
    .type   atax, @function
atax:
    # R11 = n rounded down to a multiple of four.
    movq    %rsi, %r11
    andq    $-4, %r11

    # R10 = matrix row stride in bytes.
    leaq    0(,%rsi,8), %r10

    # Initialize all n elements of y to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Linit_y_vector:
    cmpq    %r11, %rax
    jge     .Linit_y_scalar
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Linit_y_vector

.Linit_y_scalar:
    cmpq    %rsi, %rax
    jge     .Linit_y_done
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Linit_y_scalar

.Linit_y_done:
    # RDI counts down the m rows. RDX and R9 point to the
    # current matrix row and current tmp element, respectively.
.Lrow_loop:
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax

    # Accumulate four dot-product products per iteration.
.Ldot_vector:
    cmpq    %r11, %rax
    jge     .Ldot_reduce
    vmovupd (%rdx,%rax,8), %ymm2
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    # Reduce the four accumulator lanes to the scalar in XMM1.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    # Handle the remaining zero to three elements.
.Ldot_scalar:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%rdx,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ldot_scalar

.Ldot_done:
    # Save tmp[i], and broadcast it for the vector y update.
    vmovsd  %xmm1, (%r9)
    vbroadcastsd (%r9), %ymm4
    xorl    %eax, %eax

    # y[j:j+4] += A[i,j:j+4] * tmp[i].
.Ly_update_vector:
    cmpq    %r11, %rax
    jge     .Ly_update_scalar
    vmovupd (%rdx,%rax,8), %ymm2
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Ly_update_vector

    # Scalar tail of the y update; XMM1 still holds tmp[i].
.Ly_update_scalar:
    cmpq    %rsi, %rax
    jge     .Lrow_done
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    jmp     .Ly_update_scalar

.Lrow_done:
    addq    %r10, %rdx
    addq    $8, %r9
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
