    .text
    .p2align 4
    .globl combo_matvec
    .type combo_matvec, @function

combo_matvec:
    # Arguments:
    #   rdi = out, rsi = Q, xmm0 = b2, rdx = n
    #   rcx = work (unused), r8 = P, xmm1 = a1, r9 = xv
    #
    # Accumulate directly by columns:
    #   out += (a1 * xv[j]) * P[:,j] + (b2 * xv[j]) * Q[:,j]

    # r11 = number of elements handled by the four-wide vector loop.
    movq    %rdx, %r11
    andq    $-4, %r11

    # Zero out, whose initial contents are undefined.
    xorl    %r10d, %r10d
    vxorpd  %ymm15, %ymm15, %ymm15

.Lzero_vector_test:
    cmpq    %r11, %r10
    jae     .Lzero_scalar_test
    vmovupd %ymm15, (%rdi,%r10,8)
    addq    $4, %r10
    jmp     .Lzero_vector_test

.Lzero_scalar_test:
    cmpq    %rdx, %r10
    jae     .Lsetup
    vmovsd  %xmm15, (%rdi,%r10,8)
    incq    %r10
    jmp     .Lzero_scalar_test

.Lsetup:
    vbroadcastsd %xmm1, %ymm2       # a1 in every lane
    vbroadcastsd %xmm0, %ymm3       # b2 in every lane

    movq    %rdx, %rcx
    shlq    $3, %rcx                # matrix column stride in bytes
    movq    %rdx, %rax              # number of columns remaining

.Lcolumn_loop:
    vbroadcastsd (%r9), %ymm4       # xv[j]
    vmulpd  %ymm2, %ymm4, %ymm5     # a1 * xv[j]
    vmulpd  %ymm3, %ymm4, %ymm6     # b2 * xv[j]

    xorl    %r10d, %r10d            # row index

.Lvector_test:
    cmpq    %r11, %r10
    jae     .Lscalar_test

    vmovupd (%r8,%r10,8), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7     # weighted P elements

    vmovupd (%rsi,%r10,8), %ymm8
    vmulpd  %ymm6, %ymm8, %ymm8     # weighted Q elements

    vaddpd  %ymm8, %ymm7, %ymm7
    vaddpd  (%rdi,%r10,8), %ymm7, %ymm7
    vmovupd %ymm7, (%rdi,%r10,8)

    addq    $4, %r10
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %rdx, %r10
    jae     .Lnext_column

    vmovsd  (%r8,%r10,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7

    vmovsd  (%rsi,%r10,8), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8

    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  (%rdi,%r10,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi,%r10,8)

    incq    %r10
    jmp     .Lscalar_test

.Lnext_column:
    addq    %rcx, %r8               # next P column
    addq    %rcx, %rsi              # next Q column
    addq    $8, %r9                 # next xv element
    decq    %rax
    jnz     .Lcolumn_loop

    vzeroupper
    ret

    .size combo_matvec, .-combo_matvec
    .section .note.GNU-stack,"",@progbits
