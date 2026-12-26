/*
 * mm2 — two step matrix multiply ("2MM" kernel)
 *
 *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 *   D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k] * C[k][j]
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (row-major).
 *
 * Implementation notes:
 *  - Step 1 walks A linearly, and for every k streams the whole row k of B,
 *    scaling it by alpha*A[i][k] and accumulating it into tmp row i.
 *  - Step 2 scales row i of D by beta, then for every k stream adds
 *    tmp[i][k] * row k of C into row i of D.
 *  - Inner loops over the row are done with 256-bit AVX (4 doubles/vec),
 *    with 4/2/1-element tails. Uses AVX2 only for the vbroadcastsd
 *    broadcasts. No FMA, no AVX-512.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 */
    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $72, %rsp               # keeps %rsp 16-byte aligned
                                    #   0(%rsp): beta
                                    #  16(%rsp): tmp base
                                    #  24(%rsp): ni
                                    # 128(%rsp): B (stack arg), 136: C, 144: D

    /* ---------------- capture arguments ---------------- */
    mov     %rdi, %r13              # ni
    mov     %rsi, %r15              # nj
    mov     %rdx, %r14              # nk
    mov     %rcx, %r12              # nl
    mov     %r8,  %rbx              # tmp
    mov     %r8,  16(%rsp)          # remember tmp base for step 2
    mov     %r13, 24(%rsp)          # remember ni for step 2
    mov     %r9,  %rbp              # A (walked linearly in step 1)
    vmovsd  %xmm1, (%rsp)           # save beta
    # %xmm0 = alpha, used throughout step 1

    /* ---------------- tmp <- 0 ---------------- */
    mov     %r13, %rax
    imul    %r15, %rax              # ni*nj doubles
    mov     %rbx, %rdi
    mov     %rax, %rcx
    xor     %eax, %eax
    rep stosq

    /* =====================================================================
     * STEP 1: tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
     * ===================================================================== */
    mov     128(%rsp), %r10         # B base
    mov     %r15, %r11
    shl     $3, %r11                # nj*8 (bytes per row of B/tmp)
.Lrow1:
    mov     %r10, %r8               # B row pointer (restart for each row)
    mov     %r14, %rcx              # k = nk
.Lk1:
    vmulsd  (%rbp), %xmm0, %xmm2    # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm3
    add     $8, %rbp                # next A element (carries into next row)
    mov     %rbx, %rax              # dst = tmp row i
    mov     %r8,  %rsi              # src = B row k

    mov     %r15, %r9
    shr     $3, %r9
    jz      .Lj4_1
    .p2align 4
.Lj8_1:                             # 8 doubles per iteration
    vmulpd  (%rsi), %ymm3, %ymm5
    vaddpd  (%rax), %ymm5, %ymm4
    vmovupd %ymm4, (%rax)
    vmulpd  32(%rsi), %ymm3, %ymm5
    vaddpd  32(%rax), %ymm5, %ymm4
    vmovupd %ymm4, 32(%rax)
    add     $64, %rax
    add     $64, %rsi
    dec     %r9
    jnz     .Lj8_1
.Lj4_1:
    testq   $4, %r15
    jz      .Lj2_1
    vmulpd  (%rsi), %ymm3, %ymm5
    vaddpd  (%rax), %ymm5, %ymm4
    vmovupd %ymm4, (%rax)
    add     $32, %rax
    add     $32, %rsi
.Lj2_1:
    testq   $2, %r15
    jz      .Lj1_1
    vmulpd  (%rsi), %xmm3, %xmm5
    vaddpd  (%rax), %xmm5, %xmm4
    vmovupd %xmm4, (%rax)
    add     $16, %rax
    add     $16, %rsi
.Lj1_1:
    testq   $1, %r15
    jz      .Ljend1
    vmulsd  (%rsi), %xmm3, %xmm5
    vaddsd  (%rax), %xmm5, %xmm4
    vmovsd  %xmm4, (%rax)
.Ljend1:
    add     %r11, %r8               # next B row
    dec     %rcx
    jnz     .Lk1
    add     %r11, %rbx              # next tmp row
    dec     %r13
    jnz     .Lrow1

    /* =====================================================================
     * STEP 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
     * ===================================================================== */
    mov     16(%rsp), %rbx          # tmp row pointer
    mov     136(%rsp), %r10         # C base
    mov     144(%rsp), %rbp         # D row pointer
    mov     24(%rsp), %r13          # ni
    mov     %r12, %r14
    shl     $3, %r14                # nl*8 (bytes per row of C/D)
    vbroadcastsd (%rsp), %ymm6      # beta in all 4 lanes
.Lrow2:
    /* ---- D row i *= beta ---- */
    mov     %rbp, %rax
    mov     %r12, %r9
    shr     $3, %r9
    jz      .Lb4
    .p2align 4
.Lb8:
    vmulpd  (%rax), %ymm6, %ymm4
    vmovupd %ymm4, (%rax)
    vmulpd  32(%rax), %ymm6, %ymm4
    vmovupd %ymm4, 32(%rax)
    add     $64, %rax
    dec     %r9
    jnz     .Lb8
.Lb4:
    testq   $4, %r12
    jz      .Lb2
    vmulpd  (%rax), %ymm6, %ymm4
    vmovupd %ymm4, (%rax)
    add     $32, %rax
.Lb2:
    testq   $2, %r12
    jz      .Lb1
    vmulpd  (%rax), %xmm6, %xmm4
    vmovupd %xmm4, (%rax)
    add     $16, %rax
.Lb1:
    testq   $1, %r12
    jz      .Lbdone
    vmulsd  (%rax), %xmm6, %xmm4
    vmovsd  %xmm4, (%rax)
.Lbdone:
    /* ---- accumulate tmp[i][k] * C row k over all k ---- */
    mov     %r10, %r8               # C row pointer (restart for each row)
    mov     %r15, %rcx              # k = nj
    mov     %rbx, %rdx              # walks tmp[i][k]
.Lk2:
    vmovsd  (%rdx), %xmm2           # s = tmp[i][k]
    vbroadcastsd %xmm2, %ymm3
    add     $8, %rdx
    mov     %r8,  %rsi              # src = C row k
    mov     %rbp, %rax              # dst = D row i

    mov     %r12, %r9
    shr     $3, %r9
    jz      .Lj4_2
    .p2align 4
.Lj8_2:                             # 8 doubles per iteration
    vmulpd  (%rsi), %ymm3, %ymm5
    vaddpd  (%rax), %ymm5, %ymm4
    vmovupd %ymm4, (%rax)
    vmulpd  32(%rsi), %ymm3, %ymm5
    vaddpd  32(%rax), %ymm5, %ymm4
    vmovupd %ymm4, 32(%rax)
    add     $64, %rax
    add     $64, %rsi
    dec     %r9
    jnz     .Lj8_2
.Lj4_2:
    testq   $4, %r12
    jz      .Lj2_2
    vmulpd  (%rsi), %ymm3, %ymm5
    vaddpd  (%rax), %ymm5, %ymm4
    vmovupd %ymm4, (%rax)
    add     $32, %rax
    add     $32, %rsi
.Lj2_2:
    testq   $2, %r12
    jz      .Lj1_2
    vmulpd  (%rsi), %xmm3, %xmm5
    vaddpd  (%rax), %xmm5, %xmm4
    vmovupd %xmm4, (%rax)
    add     $16, %rax
    add     $16, %rsi
.Lj1_2:
    testq   $1, %r12
    jz      .Ljend2
    vmulsd  (%rsi), %xmm3, %xmm5
    vaddsd  (%rax), %xmm5, %xmm4
    vmovsd  %xmm4, (%rax)
.Ljend2:
    add     %r14, %r8               # next C row
    dec     %rcx
    jnz     .Lk2
    mov     %rdx, %rbx              # tmp row advanced by nj*8 in total
    add     %r14, %rbp              # next D row
    dec     %r13
    jnz     .Lrow2

    vzeroupper
    add     $72, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
