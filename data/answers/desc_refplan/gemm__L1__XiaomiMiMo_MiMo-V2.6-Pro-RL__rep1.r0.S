    .text
    .globl gemm
    .type gemm, @function
    .align 16
gemm:
    pushq   %rbx                    # callee saved, holds nj & -4

    vbroadcastsd %xmm1, %ymm5       # beta broadcast over 4 lanes

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = nj & ~3 : end of the 4-wide part

.LRow:
    testq   %rdi, %rdi              # rows left?
    jz      .LDone

    # ---- C[i][j] <- beta * C[i][j] ----
    xorq    %rax, %rax
.LBetaVec:
    cmpq    %rbx, %rax
    jge     .LBetaScalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .LBetaVec
.LBetaScalar:
    cmpq    %rsi, %rax
    jge     .LBetaDone
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .LBetaScalar
.LBetaDone:

    # ---- C[i][j] += alpha * A[i][k] * B[k][j] for each k ----
    xorq    %r11, %r11              # k = 0
    movq    %r9, %r10               # r10 -> row k of B
.LK:
    cmpq    %rdx, %r11
    jge     .LRowNext

    vmulsd  (%r8,%r11,8), %xmm0, %xmm3   # s = alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm2

    xorq    %rax, %rax
.LAccVec:
    cmpq    %rbx, %rax
    jge     .LAccScalar
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .LAccVec
.LAccScalar:
    cmpq    %rsi, %rax
    jge     .LAccDone
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .LAccScalar
.LAccDone:
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     # next row of B
    jmp     .LK

.LRowNext:
    leaq    (%rcx,%rsi,8), %rcx     # next row of C
    leaq    (%r8,%rdx,8), %r8       # next row of A
    decq    %rdi
    jmp     .LRow

.LDone:
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
