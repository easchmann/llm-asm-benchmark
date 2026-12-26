    .text
    .globl gemm
    .type gemm,@function
gemm:
    # Arguments on entry:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r13        # r13 = ni
    mov  %rsi, %r14        # r14 = nj
    mov  %rdx, %r15        # r15 = nk
    mov  %rcx, %rbx        # rbx = C row pointer (starts at C)
    mov  %r8,  %r12        # r12 = A row pointer (starts at A)
    # r9 already holds B (constant base pointer)

    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta broadcast (xmm1 low64 still = beta)

    mov  %r14, %r11
    and  $-4, %r11          # r11 = nj rounded down to multiple of 4

    xor  %rdi, %rdi         # rdi = i = 0

.Louter_loop:
    cmp  %r13, %rdi
    jge  .Louter_done

    # ---- Step 1: C[i][j] = beta * C[i][j] ----
    xor  %r10, %r10         # j = 0

.Lscale_vec:
    cmp  %r11, %r10
    jge  .Lscale_tail
    vmovupd (%rbx,%r10,8), %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6
    vmovupd %ymm6, (%rbx,%r10,8)
    add  $4, %r10
    jmp  .Lscale_vec

.Lscale_tail:
    cmp  %r14, %r10
    jge  .Lscale_done
    vmovsd (%rbx,%r10,8), %xmm6
    vmulsd %xmm1, %xmm6, %xmm6
    vmovsd %xmm6, (%rbx,%r10,8)
    inc  %r10
    jmp  .Lscale_tail

.Lscale_done:

    # ---- Step 2: for k in 0..nk-1 ----
    mov  %r9, %rdx          # rdx = B row pointer, starts at B
    xor  %rsi, %rsi         # rsi = k = 0

.Lk_loop:
    cmp  %r15, %rsi
    jge  .Lk_done

    vmovsd (%r12,%rsi,8), %xmm5    # A[i][k]
    vmulsd %xmm0, %xmm5, %xmm5     # t = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm5      # broadcast t into ymm5

    xor  %r10, %r10        # j = 0

.Lmac_vec:
    cmp  %r11, %r10
    jge  .Lmac_tail
    vmovupd (%rbx,%r10,8), %ymm6   # C[i][j..j+3]
    vmovupd (%rdx,%r10,8), %ymm7   # B[k][j..j+3]
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6
    vmovupd %ymm6, (%rbx,%r10,8)
    add  $4, %r10
    jmp  .Lmac_vec

.Lmac_tail:
    cmp  %r14, %r10
    jge  .Lmac_done
    vmovsd (%rbx,%r10,8), %xmm6
    vmovsd (%rdx,%r10,8), %xmm7
    vmulsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm6
    vmovsd %xmm6, (%rbx,%r10,8)
    inc  %r10
    jmp  .Lmac_tail

.Lmac_done:
    lea  (%rdx,%r14,8), %rdx   # advance B row pointer by nj elements
    inc  %rsi
    jmp  .Lk_loop

.Lk_done:
    lea  (%rbx,%r14,8), %rbx   # advance C row pointer by nj elements
    lea  (%r12,%r15,8), %r12   # advance A row pointer by nk elements

    inc  %rdi
    jmp  .Louter_loop

.Louter_done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size gemm, .-gemm
