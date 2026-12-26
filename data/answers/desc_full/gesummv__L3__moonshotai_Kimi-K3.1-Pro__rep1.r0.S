.text
.globl gesummv
.type gesummv, @function

gesummv:
    # rax = row size in bytes, also the total size of each vector.
    movq    %rdi, %rax
    salq    $3, %rax

    # rcx = byte limit for the main eight-column vector loop.
    movq    %rax, %rcx
    andq    $-64, %rcx

    # r10 = number of rows remaining.
    movq    %rdi, %r10

    .p2align 4
.Lrow_loop:
    xorl    %r11d, %r11d          # Byte offset within the current row.

    # Two accumulators for each matrix, used on alternate groups of four.
    vxorpd  %ymm2, %ymm2, %ymm2  # A, columns 0..3 of each group
    vxorpd  %ymm3, %ymm3, %ymm3  # B, columns 0..3 of each group
    vxorpd  %ymm4, %ymm4, %ymm4  # A, columns 4..7 of each group
    vxorpd  %ymm5, %ymm5, %ymm5  # B, columns 4..7 of each group

    .p2align 4
.Lvector8_loop:
    cmpq    %rcx, %r11
    jae     .Lvector8_done

    vmovupd (%r8,%r11), %ymm6
    vmulpd  (%rsi,%r11), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  (%rdx,%r11), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd 32(%r8,%r11), %ymm6
    vmulpd  32(%rsi,%r11), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  32(%rdx,%r11), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $64, %r11
    jmp     .Lvector8_loop

.Lvector8_done:
    # After processing multiples of eight, bit 2 of n indicates whether
    # one final group of four columns remains.
    testq   $4, %rdi
    jz      .Lvector4_done

    vmovupd (%r8,%r11), %ymm6
    vmulpd  (%rsi,%r11), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  (%rdx,%r11), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $32, %r11

.Lvector4_done:
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    # Horizontally reduce the A accumulator to xmm2[0].
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    # Horizontally reduce the B accumulator to xmm3[0].
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    # Process the remaining zero to three columns.
    .p2align 4
.Lscalar_loop:
    cmpq    %rax, %r11
    jae     .Lscalar_done

    vmovsd  (%r8,%r11), %xmm6
    vmulsd  (%rsi,%r11), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx,%r11), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    addq    $8, %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # y[i] = alpha * dot(A[i], x) + beta * dot(B[i], x).
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    addq    %rax, %rsi
    addq    %rax, %rdx
    addq    $8, %r9
    decq    %r10
    jne     .Lrow_loop

    vzeroupper
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits
