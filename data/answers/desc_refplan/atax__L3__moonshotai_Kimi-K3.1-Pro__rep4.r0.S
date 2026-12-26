    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n rounded down to a multiple of four.
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y[0..n-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
.Latax_clear_vector:
    cmpq    %r11, %r10
    jge     .Latax_clear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Latax_clear_vector

.Latax_clear_scalar:
    cmpq    %rsi, %r10
    jge     .Latax_clear_done
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Latax_clear_scalar

.Latax_clear_done:
    # Each iteration handles one row of A.  rdx points to that row and
    # r9 points to its corresponding element of tmp.
.Latax_row_loop:
    # Compute tmp[i] = dot(A[i], x), using four vector partial sums.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10

.Latax_dot_vector:
    cmpq    %r11, %r10
    jge     .Latax_dot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Latax_dot_vector

.Latax_dot_reduce:
    # Add the high two lanes to the low two, then add the remaining pair.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Latax_dot_scalar:
    cmpq    %rsi, %r10
    jge     .Latax_dot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Latax_dot_scalar

.Latax_dot_done:
    vmovsd  %xmm0, (%r9)

    # Broadcast tmp[i] and accumulate y += A[i] * tmp[i].
    vbroadcastsd (%r9), %ymm1
    xorq    %r10, %r10

.Latax_update_vector:
    cmpq    %r11, %r10
    jge     .Latax_update_scalar
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,%r10,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Latax_update_vector

.Latax_update_scalar:
    cmpq    %rsi, %r10
    jge     .Latax_row_done
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .Latax_update_scalar

.Latax_row_done:
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .Latax_row_loop

    vzeroupper
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
