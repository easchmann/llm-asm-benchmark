    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and precompute sizes/strides.
    movq    %rcx, %rbx              # current C row
    movq    %r8, %rbp               # current A row
    movq    %rdi, %r12              # outer rows remaining
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rsi, %r15
    andq    $-4, %r15               # nj rounded down to a multiple of 4
    leaq    (,%rsi,8), %r8          # 8*nj: C and B row stride
    leaq    (,%rdx,8), %rsi         # 8*nk: A row stride

    vbroadcastsd %xmm1, %ymm3       # beta in all four lanes

.Louter_row:
    # Scale the current C row by beta.
    xorl    %r11d, %r11d            # j = 0

.Lscale_vector:
    cmpq    %r15, %r11
    jae     .Lscale_tail
    vmovupd (%rbx,%r11,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%r11,8)
    addq    $4, %r11
    jmp     .Lscale_vector

.Lscale_tail:
    cmpq    %r13, %r11
    jae     .Lscale_done
    vmovsd  (%rbx,%r11,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%r11,8)
    incq    %r11
    jmp     .Lscale_tail

.Lscale_done:
    movq    %r9, %rdx               # current B row = B
    xorl    %r10d, %r10d            # k = 0

.Lk_loop:
    cmpq    %r14, %r10
    jae     .Lrow_done

    # s = alpha * A[i,k], in both scalar and broadcast form.
    vmovsd  (%rbp,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %r11d, %r11d            # j = 0

.Lupdate_vector:
    cmpq    %r15, %r11
    jae     .Lupdate_tail
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm5     # s * B[k,j:j+3]
    vmovupd (%rbx,%r11,8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%r11,8)
    addq    $4, %r11
    jmp     .Lupdate_vector

.Lupdate_tail:
    cmpq    %r13, %r11
    jae     .Lk_done
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5     # s * B[k,j]
    vmovsd  (%rbx,%r11,8), %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%r11,8)
    incq    %r11
    jmp     .Lupdate_tail

.Lk_done:
    incq    %r10
    addq    %r8, %rdx               # advance to the next B row
    jmp     .Lk_loop

.Lrow_done:
    addq    %r8, %rbx               # advance to the next C row
    addq    %rsi, %rbp              # advance to the next A row
    decq    %r12
    jne     .Louter_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
