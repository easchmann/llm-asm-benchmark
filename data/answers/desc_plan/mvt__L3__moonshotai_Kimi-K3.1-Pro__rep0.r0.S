    .text
    .globl mvt
    .type mvt, @function
mvt:
    # RAX = n rounded down to a multiple of four.
    movq    %rdi, %rax
    andq    $-4, %rax

    # R10 = row index i; R9 already points to A[0,0].
    xorl    %r10d, %r10d

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    vbroadcastsd (%r8,%r10,8), %ymm5
    xorl    %r11d, %r11d              # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jae     .Lvector_done

    vmovupd (%r9,%r11,8), %ymm1       # A[i,j..j+3]
    vmovupd (%rcx,%r11,8), %ymm2      # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm5, %ymm1, %ymm1       # A values * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce the four-lane dot-product accumulator to XMM0's low double.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %rdi, %r11
    jae     .Lrow_finish

    vmovsd  (%r9,%r11,8), %xmm1       # A[i,j]
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%rdx,%r11,8), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_finish:
    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)

    # Advance R9 by one row: 8*n bytes.
    movq    %rdi, %r11
    shlq    $3, %r11
    addq    %r11, %r9

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
