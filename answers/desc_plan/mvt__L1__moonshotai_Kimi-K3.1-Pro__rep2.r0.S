.text
.globl mvt
.type mvt, @function
mvt:
    # r11 = n rounded down to a multiple of four.
    movq    %rdi, %r11
    andq    $-4, %r11

    # rax = number of rows remaining.
    movq    %rdi, %rax

.Lrow_loop:
    xorl    %r10d, %r10d                # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0         # x1 dot-product accumulator
    vbroadcastsd (%r8), %ymm3           # y_2[i] in every lane

.Lvector_test:
    cmpq    %r11, %r10
    jae     .Lreduce

    # Load four A values and accumulate A[i][j] * y_1[j].
    vmovupd (%r9,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Reuse A to update four contiguous x2 elements.
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%rdx,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r10,8)

    addq    $4, %r10
    jmp     .Lvector_test

.Lreduce:
    # Reduce the four-lane accumulator to one scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_test:
    cmpq    %rdi, %r10
    jae     .Lstore_x1

    vmovsd  (%r9,%r10,8), %xmm1         # A[i][j]
    vmovsd  (%rcx,%r10,8), %xmm2        # y_1[j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm1, %xmm1         # A[i][j] * y_2[i]
    vmovsd  (%rdx,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10,8)

    incq    %r10
    jmp     .Lscalar_test

.Lstore_x1:
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)

    # Advance to the next row.
    leaq    (%r9,%rdi,8), %r9
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rax
    jnz     .Lrow_loop

    vzeroupper
    ret
.size mvt, .-mvt

.section .note.GNU-stack,"",@progbits
