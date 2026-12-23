/* 
 * Matrix multiplication chain: G = (A * B) * (C * D)
 * Uses E and F as scratch space for intermediate results.
 * x86-64 assembly with AVX2 (no AVX-512).
 */

.section .text
.globl mm3
.type mm3, @function
mm3:
    /* 
     * System V AMD64 calling convention:
     * RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E
     * Stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
     */

    /* Save callee-saved registers we will use for parameters */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load parameters into registers */
    movq    %rdi, %rbx        /* ni  */
    movq    %rsi, %rbp        /* nj  */
    movq    %rdx, %r12        /* nk  */
    movq    %rcx, %r13        /* nl  */
    movq    %r8,  %r14        /* nm  */
    movq    %r9,  %r15        /* E   */

    movq    8(%rsp),  %r10    /* A   */
    movq    16(%rsp), %r11    /* B   */
    movq    24(%rsp), %rax    /* F   */
    movq    32(%rsp), %rcx    /* C   */
    movq    40(%rsp), %rdx    /* D   */
    movq    48(%rsp), %rsi    /* G   */

    /* ------------------------------------------------------------------ */
    /* 1) E = A * B   (ni x nk) * (nk x nj) -> ni x nj                   */
    /* ------------------------------------------------------------------ */
    /* Registers for this multiplication:
     *   M = ni  (RBX), N = nj (RBP), K = nk (R12)
     *   A_ptr = R10, B_ptr = R11, C_ptr = R15 (E)
     * Temporaries: RDI=i, RSI=k, RAX=j, RCX=N4, RDX=base_B, R8=base_A, R9=base_C, R10=kN (reused)
     */

    /* Compute N4 = nj & ~3 */
    movq    %rbp, %rcx
    andq    $-4, %rcx

    /* i loop */
    xorq    %rdi, %rdi
.L_i_loop1:
    cmpq    %rbx, %rdi
    jge     .L_i_end1

    /* base_A = A + i * nk * 8 */
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r10, %rax, 8), %r8

    /* base_C = E + i * nj * 8 */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    (%r15, %rax, 8), %r9

    /* Zero vector part of row */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec1:
    cmpq    %rcx, %rax
    jge     .L_zero_vec_end1
    vmovupd %ymm0, (%r9, %rax, 8)
    addq    $4, %rax
    jmp     .L_zero_vec1
.L_zero_vec_end1:

    /* k loop */
    xorq    %rsi, %rsi
.L_k_loop1:
    cmpq    %r12, %rsi
    jge     .L_k_end1

    /* Load a = A[i*nk + k] and broadcast */
    vmovsd  (%r8, %rsi, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Compute base_B = B + k * nj * 8 */
    movq    %rsi, %r10
    imulq   %rbp, %r10
    leaq    (%r11, %r10, 8), %rdx

    /* j loop (vectorized) */
    xorq    %rax, %rax
.L_j_loop1:
    cmpq    %rcx, %rax
    jge     .L_j_end1

    vmovupd (%rdx, %rax, 8), %ymm2      /* b_vec */
    vmovupd (%r9, %rax, 8),  %ymm3      /* c_vec */
    vmulpd  %ymm1, %ymm2, %ymm4         /* a * b_vec */
    vaddpd  %ymm4, %ymm3, %ymm3         /* c_vec += ... */
    vmovupd %ymm3, (%r9, %rax, 8)

    addq    $4, %rax
    jmp     .L_j_loop1
.L_j_end1:

    /* Remainder loop (scalar) */
    movq    %rcx, %rax
.L_rem_j1:
    cmpq    %rbp, %rax
    jge     .L_rem_j_end1

    vmovsd  (%rdx, %rax, 8), %xmm2
    vmovsd  (%r9, %rax, 8),  %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9, %rax, 8)

    incq    %rax
    jmp     .L_rem_j1
.L_rem_j_end1:

    incq    %rsi
    jmp     .L_k_loop1
.L_k_end1:

    incq    %rdi
    jmp     .L_i_loop1
.L_i_end1:

    /* ------------------------------------------------------------------ */
    /* 2) F = C * D   (nj x nm) * (nm x nl) -> nj x nl                   */
    /* ------------------------------------------------------------------ */
    /* Registers:
     *   M = nj (RBP), N = nl (R13), K = nm (R14)
     *   A_ptr = RCX (C matrix), B_ptr = RDX (D matrix), C_ptr = RAX (F)
     * Temporaries: RDI=i, R12=k, R8=j, R9=N4, R10=base_A/base_B, R11=base_C
     * Preserved: RBX(ni), R15(E), RSI(G), R13(nl), R14(nm), RBP(nj), RCX(A_ptr), RDX(B_ptr), RAX(C_ptr)
     */

    /* Compute N4 = nl & ~3 */
    movq    %r13, %r9
    andq    $-4, %r9

    /* i loop */
    xorq    %rdi, %rdi
.L_i_loop2:
    cmpq    %rbp, %rdi
    jge     .L_i_end2

    /* base_A = C + i * nm * 8 */
    movq    %rdi, %r10
    imulq   %r14, %r10
    leaq    (%rcx, %r10, 8), %r10

    /* base_C = F + i * nl * 8 */
    movq    %rdi, %r11
    imulq   %r13, %r11
    leaq    (%rax, %r11, 8), %r11

    /* Zero vector part */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec2:
    cmpq    %r9, %rax
    jge     .L_zero_vec_end2
    vmovupd %ymm0, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .L_zero_vec2
.L_zero_vec_end2:

    /* k loop */
    xorq    %r12, %r12
.L_k_loop2:
    cmpq    %r14, %r12
    jge     .L_k_end2

    /* Load a = C[i*nm + k] */
    vmovsd  (%r10, %r12, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* base_B = D + k * nl * 8 (reuse R10 for kN then base_B) */
    movq    %r12, %r10
    imulq   %r13, %r10
    leaq    (%rdx, %r10, 8), %r10

    /* j loop */
    xorq    %r8, %r8
.L_j_loop2:
    cmpq    %r9, %r8
    jge     .L_j_end2

    vmovupd (%r10, %r8, 8), %ymm2
    vmovupd (%r11, %r8, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %r8, 8)

    addq    $4, %r8
    jmp     .L_j_loop2
.L_j_end2:

    /* Remainder */
    movq    %r9, %r8
.L_rem_j2:
    cmpq    %r13, %r8
    jge     .L_rem_j_end2

    vmovsd  (%r10, %r8, 8), %xmm2
    vmovsd  (%r11, %r8, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %r8, 8)

    incq    %r8
    jmp     .L_rem_j2
.L_rem_j_end2:

    incq    %r12
    jmp     .L_k_loop2
.L_k_end2:

    incq    %rdi
    jmp     .L_i_loop2
.L_i_end2:

    /* ------------------------------------------------------------------ */
    /* 3) G = E * F   (ni x nj) * (nj x nl) -> ni x nl                   */
    /* ------------------------------------------------------------------ */
    /* Registers:
     *   M = ni (RBX), N = nl (R13), K = nj (RBP)
     *   A_ptr = R15 (E), B_ptr = RAX (F), C_ptr = RSI (G)
     * Temporaries: RDI=i, R12=k, R8=j, R9=N4, R10=base_A/base_B, R11=base_C
     * Preserved: RBX, RBP, R13, R15, RAX, RSI
     */

    /* Compute N4 = nl & ~3 (already in R9 from previous step, but recompute for safety) */
    movq    %r13, %r9
    andq    $-4, %r9

    /* i loop */
    xorq    %rdi, %rdi
.L_i_loop3:
    cmpq    %rbx, %rdi
    jge     .L_i_end3

    /* base_A = E + i * nj * 8 */
    movq    %rdi, %r10
    imulq   %rbp, %r10
    leaq    (%r15, %r10, 8), %r10

    /* base_C = G + i * nl * 8 */
    movq    %rdi, %r11
    imulq   %r13, %r11
    leaq    (%rsi, %r11, 8), %r11

    /* Zero vector part */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec3:
    cmpq    %r9, %rax
    jge     .L_zero_vec_end3
    vmovupd %ymm0, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .L_zero_vec3
.L_zero_vec_end3:

    /* k loop */
    xorq    %r12, %r12
.L_k_loop3:
    cmpq    %rbp, %r12
    jge     .L_k_end3

    /* Load a = E[i*nj + k] */
    vmovsd  (%r10, %r12, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* base_B = F + k * nl * 8 (reuse R10) */
    movq    %r12, %r10
    imulq   %r13, %r10
    leaq    (%rax, %r10, 8), %r10

    /* j loop */
    xorq    %r8, %r8
.L_j_loop3:
    cmpq    %r9, %r8
    jge     .L_j_end3

    vmovupd (%r10, %r8, 8), %ymm2
    vmovupd (%r11, %r8, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %r8, 8)

    addq    $4, %r8
    jmp     .L_j_loop3
.L_j_end3:

    /* Remainder */
    movq    %r9, %r8
.L_rem_j3:
    cmpq    %r13, %r8
    jge     .L_rem_j_end3

    vmovsd  (%r10, %r8, 8), %xmm2
    vmovsd  (%r11, %r8, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %r8, 8)

    incq    %r8
    jmp     .L_rem_j3
.L_rem_j_end3:

    incq    %r12
    jmp     .L_k_loop3
.L_k_end3:

    incq    %rdi
    jmp     .L_i_loop3
.L_i_end3:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
