    .text
    .globl mvt
    .type mvt, @function

mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # four-lane dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3 # y_2[i]
    xorl    %r11d, %r11d            # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jae     .Lvector_done

    vmovupd (%r9,%r11,8), %ymm4     # A[i][j..j+3]

    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce the four double-precision lanes to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2

.Lscalar_loop:
    cmpq    %rdi, %r11
    jae     .Lrow_finish

    vmovsd  (%r9,%r11,8), %xmm4     # A[i][j]

    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_finish:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)

    leaq    (%r9,%rdi,8), %r9       # advance A by one row: 8*n bytes
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
