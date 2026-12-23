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
    vmovapd %xmm0, %xmm6        # save alpha
    vmovapd %xmm1, %xmm7        # save beta

    movq    %rdi, %rbp          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r15          # C
    movq    %r8, %r14           # A
    movq    %r9, %r10           # B (will use r10 for current B row pointer)

    movq    %r12, %rbx
    andq    $-4, %rbx           # vector limit for columns

    vbroadcastsd %xmm7, %ymm5   # beta broadcast

    xorl    %edi, %edi          # i = 0
.Lrow_loop:
    cmpq    %rbp, %rdi
    jge     .Ldone

    # Scale C row by beta
    movq    %r15, %rax          # C row pointer
    xorl    %ecx, %ecx          # j = 0

    # Vector part for beta scaling
.Lbeta_vec:
    cmpq    %rbx, %rcx
    jge     .Lbeta_scalar_start
    vmovupd (%rax), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $4, %rcx
    jmp     .Lbeta_vec

.Lbeta_scalar_start:
    # Scalar part for beta scaling
.Lbeta_scalar:
    cmpq    %r12, %rcx
    jge     .Lbeta_done
    movsd   (%rax), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    incq    %rcx
    jmp     .Lbeta_scalar

.Lbeta_done:
    # k loop
    xorl    %r11d, %r11d        # k = 0
    movq    %r9, %r10           # B row pointer (reset for each row)

.Lk_loop:
    cmpq    %r13, %r11
    jge     .Lrow_next

    # s = alpha * A[i][k]
    movsd   (%r14,%r11,8), %xmm0
    mulsd   %xmm6, %xmm0
    vbroadcastsd %xmm0, %ymm2   # ymm2 = s broadcast

    # vector part
    movq    %r15, %rax          # C row pointer
    movq    %r10, %rsi          # B row pointer
    xorl    %ecx, %ecx          # j = 0

.Lk_vec:
    cmpq    %rbx, %rcx
    jge     .Lk_scalar_start
    vmovupd (%rax), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    addq    $32, %rsi
    addq    $4, %rcx
    jmp     .Lk_vec

.Lk_scalar_start:
    # Scalar part for k loop
.Lk_scalar:
    cmpq    %r12, %rcx
    jge     .Lk_done
    movsd   (%rax), %xmm3
    movsd   (%rsi), %xmm4
    mulsd   %xmm0, %xmm4        # s * B
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rsi
    incq    %rcx
    jmp     .Lk_scalar

.Lk_done:
    incq    %r11
    addq    %r12, %r10          # B row += nj * 8
    jmp     .Lk_loop

.Lrow_next:
    addq    %r12, %r15          # C row += nj * 8
    addq    %r13, %r14          # A row += nk * 8
    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemm, .-gemm
