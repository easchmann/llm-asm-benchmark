    .text
    .globl mvt
    .type mvt, @function
mvt:
    # r10 = number of rows remaining
    # rax = R = 8*n, the row size in bytes
    # rdi = V = R rounded down to a multiple of 32
    movq    %rdi, %r10
    leaq    0(,%rdi,8), %rax
    andq    $-32, %rdi

    .p2align 4
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0       # vector dot-product accumulator
    vbroadcastsd (%r8), %ymm4         # y_2[i]
    xorl    %r11d, %r11d              # byte offset within this row

    .p2align 4
.Lvector_test:
    cmpq    %rdi, %r11
    jae     .Lreduce

    vmovupd (%r9,%r11), %ymm1         # four values from A[i,:]
    vmovupd (%rcx,%r11), %ymm2        # four values from y_1
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm4, %ymm1, %ymm1       # A values times y_2[i]
    vmovupd (%rdx,%r11), %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r11)

    addq    $32, %r11
    jmp     .Lvector_test

.Lreduce:
    # Reduce the four vector lanes to the low element of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    .p2align 4
.Lscalar_test:
    cmpq    %rax, %r11
    jae     .Lrow_done

    vmovsd  (%r9,%r11), %xmm1         # A[i,j]
    vmulsd  (%rcx,%r11), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%rdx,%r11), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%r11)

    addq    $8, %r11
    jmp     .Lscalar_test

.Lrow_done:
    vaddsd  (%rsi), %xmm0, %xmm0      # include the initial x1[i]
    vmovsd  %xmm0, (%rsi)

    addq    %rax, %r9                 # next row of A
    addq    $8, %rsi                  # next x1 element
    addq    $8, %r8                   # next y_2 element
    decq    %r10
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
