    .text
    .globl mvt
    .type mvt, @function
mvt:
    # r10 = n rounded down to a multiple of four
    movq    %rdi, %r10
    andq    $-4, %r10

    # rax = number of rows remaining
    movq    %rdi, %rax

.Lrow_loop:
    # Four partial sums for the current row's dot product.
    vxorpd  %ymm0, %ymm0, %ymm0

    # Broadcast y_2[i]; its low lane is also used by the scalar tail.
    vbroadcastsd (%r8), %ymm1

    xorl    %r11d, %r11d              # j = 0
    cmpq    %r10, %r11
    jae     .Lreduce

.Lvector_loop:
    # Load A[i,j..j+3] and y_1[j..j+3].
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd (%rcx,%r11,8), %ymm3

    # Accumulate A[i,j] * y_1[j] into the four dot-product lanes.
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Update x2[j..j+3] using the same four matrix elements.
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r11,8)

    addq    $4, %r11
    cmpq    %r10, %r11
    jb      .Lvector_loop

.Lreduce:
    # Add the high and low 128-bit halves, then the two remaining lanes.
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    cmpq    %rdi, %r11
    jae     .Lfinish_row

.Lscalar_tail:
    vmovsd  (%r9,%r11,8), %xmm2       # A[i,j]

    # Add A[i,j] * y_1[j] to the row's scalar dot-product sum.
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    # x2[j] += A[i,j] * y_2[i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lscalar_tail

.Lfinish_row:
    # x1[i] += completed dot product.
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq    $8, %rsi                  # Advance to x1[i+1].
    addq    $8, %r8                   # Advance to y_2[i+1].
    leaq    (%r9,%rdi,8), %r9         # Advance A by one row.

    decq    %rax
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
