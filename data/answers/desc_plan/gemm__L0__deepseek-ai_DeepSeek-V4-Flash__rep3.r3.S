    .text
    .globl  gemm

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp              # space for xmm6-xmm9 (4 * 16 bytes)

    vmovupd %xmm6, (%rsp)
    vmovupd %xmm7, 16(%rsp)
    vmovupd %xmm8, 32(%rsp)
    vmovupd %xmm9, 48(%rsp)

    # Save args into callee-saved regs
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # C
    movq    %r8,  %rbx          # A
    movq    %r9,  %rbp          # B

    movsd   %xmm0, %xmm6        # alpha
    movsd   %xmm1, %xmm7        # beta

    # For loops
    xorq    %rdi, %rdi          # i = 0
.Li_loop:
    cmpq    %r12, %rdi
    jge     .Ldone

    # C_row = C + i*nj*8
    movq    %r13, %rax
    imulq   %rdi, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r10   # r10 = C_row

    # ---- beta scaling of C row ----
    xorq    %rdx, %rdx          # j = 0
    movq    %r13, %rcx
    andq    $-4, %rcx           # nj_main = nj & ~3
    vbroadcastsd %xmm7, %ymm8   # ymm8 = beta

.Lbeta_vecloop:
    cmpq    %rcx, %rdx
    jge     .Lbeta_scalar
    vmovupd (%r10, %rdx, 8), %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rdx, 8)
    addq    $4, %rdx
    jmp     .Lbeta_vecloop

.Lbeta_scalar:
    cmpq    %r13, %rdx
    jge     .Lbeta_done
    movsd   (%r10, %rdx, 8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r10, %rdx, 8)
    incq    %rdx
    jmp     .Lbeta_scalar

.Lbeta_done:

    # ---- accumulation: for k = 0 .. nk-1 ----
    xorq    %rsi, %rsi          # k = 0
.Lk_loop:
    cmpq    %r14, %rsi
    jge     .Lk_done

    # a_val = A[i*nk + k]
    movq    %r14, %rax
    imulq   %rdi, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%rbx, %rax), %xmm0   # a_val
    vmulsd  %xmm6, %xmm0, %xmm0   # scale = alpha * a_val
    vbroadcastsd %xmm0, %ymm9     # ymm9 = scale

    # B_row = B + k*nj*8
    movq    %r13, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    leaq    (%rbp, %rax), %r11    # r11 = B_row

    # j vector loop
    xorq    %rdx, %rdx            # j = 0
    movq    %r13, %rcx
    andq    $-4, %rcx             # nj_main

.Lacc_vecloop:
    cmpq    %rcx, %rdx
    jge     .Lacc_scalar
    vmovupd (%r11, %rdx, 8), %ymm0    # B[k][j..j+3]
    vmulpd  %ymm9, %ymm0, %ymm0       # *scale
    vmovupd (%r10, %rdx, 8), %ymm1    # C_row[j..j+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10, %rdx, 8)
    addq    $4, %rdx
    jmp     .Lacc_vecloop

.Lacc_scalar:
    cmpq    %r13, %rdx
    jge     .Lacc_done
    movsd   (%r11, %rdx, 8), %xmm0
    vmulsd  %xmm0, %xmm9, %xmm0
    movsd   (%r10, %rdx, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10, %rdx, 8)
    incq    %rdx
    jmp     .Lacc_scalar

.Lacc_done:
    incq    %rsi
    jmp     .Lk_loop

.Lk_done:
    incq    %rdi
    jmp     .Li_loop

.Ldone:
    vzeroupper
    vmovupd 48(%rsp), %xmm9
    vmovupd 32(%rsp), %xmm8
    vmovupd 16(%rsp), %xmm7
    vmovupd (%rsp), %xmm6
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
