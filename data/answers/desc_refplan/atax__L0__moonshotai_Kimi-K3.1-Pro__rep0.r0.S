    .text
    .globl  atax
    .type   atax, @function
atax:
    # r11 = n rounded down to a multiple of four.
    movq    %rsi, %r11
    andq    $-4, %r11

    vxorpd  %ymm0, %ymm0, %ymm0

    # Clear y[j] for all j.
    xorl    %r10d, %r10d
.Lclear_y_vector:
    cmpq    %r11, %r10
    jge     .Lclear_y_tail
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_y_vector

.Lclear_y_tail:
    cmpq    %rsi, %r10
    jge     .Lrows_begin
    vmovsd  %xmm0, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lclear_y_tail

.Lrows_begin:
    testq   %rdi, %rdi
    jle     .Lreturn

.Lrow_loop:
    # Compute tmp[i] = dot(A[i,*], x).
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %r10d, %r10d

.Ldot_vector:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vector

.Ldot_reduce:
    # Add the four vector lanes into the low scalar lane of xmm1.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Ldot_tail:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %r10
    jmp     .Ldot_tail

.Ldot_done:
    vmovsd  %xmm1, (%r9)
    vbroadcastsd (%r9), %ymm3

    # Compute y[j] += A[i,j] * tmp[i].
    xorl    %r10d, %r10d
.Lupdate_y_vector:
    cmpq    %r11, %r10
    jge     .Lupdate_y_tail
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vmovupd (%r8,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupdate_y_vector

.Lupdate_y_tail:
    cmpq    %rsi, %r10
    jge     .Lrow_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r8,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupdate_y_tail

.Lrow_done:
    # Advance to the next matrix row and tmp element.
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .Lrow_loop

.Lreturn:
    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
