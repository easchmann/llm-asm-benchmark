    .text
    .globl combo_matvec
    .type combo_matvec, @function
    .p2align 4
combo_matvec:
    # System V argument registers:
    #   rdi = out, rsi = Q, xmm0 = b2, rdx = n
    #   rcx = work (unused), r8 = P, xmm1 = a1, r9 = xv
    #
    # Accumulate directly into out, one matrix column at a time:
    #   out += (a1 * xv[j]) * P[:,j] + (b2 * xv[j]) * Q[:,j]
    # The first column initializes out, whose original contents are undefined.

    # Coefficients for column zero.
    vmulsd  (%r9), %xmm1, %xmm3       # a1 * xv[0]
    vmulsd  (%r9), %xmm0, %xmm4       # b2 * xv[0]
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    movq    %rdx, %rcx                # remaining rows
    movq    %rdi, %r11                # output cursor

.Lfirst_vector_loop:
    cmpq    $4, %rcx
    jb      .Lfirst_tail_test

    vmovupd (%r8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%rsi), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11)

    addq    $32, %r8
    addq    $32, %rsi
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lfirst_vector_loop

.Lfirst_tail_test:
    testq   %rcx, %rcx
    jz      .Lfirst_done

.Lfirst_scalar_loop:
    vmovsd  (%r8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%rsi), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11)

    addq    $8, %r8
    addq    $8, %rsi
    addq    $8, %r11
    decq    %rcx
    jnz     .Lfirst_scalar_loop

.Lfirst_done:
    cmpq    $1, %rdx
    je      .Ldone

    movq    $1, %rax                  # column index j

.Lcolumn_loop:
    vmulsd  (%r9,%rax,8), %xmm1, %xmm3
    vmulsd  (%r9,%rax,8), %xmm0, %xmm4
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    movq    %rdx, %rcx
    movq    %rdi, %r11

.Lvector_loop:
    cmpq    $4, %rcx
    jb      .Ltail_test

    vmovupd (%r8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%rsi), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd (%r11), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%r11)

    addq    $32, %r8
    addq    $32, %rsi
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lvector_loop

.Ltail_test:
    testq   %rcx, %rcx
    jz      .Lcolumn_done

.Lscalar_loop:
    vmovsd  (%r8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%rsi), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  (%r11), %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11)

    addq    $8, %r8
    addq    $8, %rsi
    addq    $8, %r11
    decq    %rcx
    jnz     .Lscalar_loop

.Lcolumn_done:
    incq    %rax
    cmpq    %rdx, %rax
    jne     .Lcolumn_loop

.Ldone:
    vzeroupper
    ret

    .size combo_matvec, .-combo_matvec
    .section .note.GNU-stack,"",@progbits
