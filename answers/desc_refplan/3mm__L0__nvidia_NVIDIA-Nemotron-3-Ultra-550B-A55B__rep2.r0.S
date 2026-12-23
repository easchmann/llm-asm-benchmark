/* 
 * mm3 - Matrix multiplication chain: G = (A*B) * (C*D) 
 * with intermediate E = A*B and F = C*D.
 * All matrices are row-major double precision.
 * 
 * System V AMD64 ABI calling convention.
 * Arguments on entry:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   Stack: [rsp+8] = A, [rsp+16] = B, [rsp+24] = F, 
 *          [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
 */

.section .text
.align 16
.globl mm3
.type mm3, @function

mm3:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* After pushes, stack arguments are at:
     *   56(%rsp) = A,  64(%rsp) = B,  72(%rsp) = F,
     *   80(%rsp) = C,  88(%rsp) = D,  96(%rsp) = G
     */

    /* ============================================================
     * Product 1: E = A * B   (p=ni, r=nk, q=nj)
     *   X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
     *   p in rdi, r in rdx, q in rsi
     * ============================================================ */
    movq    %rsi, %r10          /* q = nj */
    andq    $-4, %r10           /* r10 = q & -4 (vector width) */
    movq    %r9, %r13           /* r13 = current row of X (E) */
    movq    56(%rsp), %r14      /* r14 = current row of Y (A) */
    movq    64(%rsp), %r12      /* r12 = base of Z (B) */
    xorq    %rbx, %rbx          /* i = 0 */

.p1_row_loop:
    cmpq    %rdi, %rbx          /* i < ni ? */
    jge     .p1_done

    /* Zero row i of E (length q = nj) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.p1_zero_vec:
    cmpq    %r10, %rax
    jge     .p1_zero_sca
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p1_zero_vec
.p1_zero_sca:
    cmpq    %rsi, %rax
    jge     .p1_zero_done
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p1_zero_sca
.p1_zero_done:

    movq    %r12, %r15          /* r15 = current row of Z (B) */
    xorq    %rbp, %rbp          /* k = 0 */

.p1_k_loop:
    cmpq    %rdx, %rbp          /* k < nk ? */
    jge     .p1_k_done

    /* Broadcast A[i*nk + k] into ymm0 */
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vectorized j loop (step 4) */
    xorq    %rax, %rax
.p1_j_vec:
    cmpq    %r10, %rax
    jge     .p1_j_sca
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p1_j_vec

.p1_j_sca:
    cmpq    %rsi, %rax
    jge     .p1_j_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p1_j_sca

.p1_j_done:
    addq    %rsi, %r15          /* advance Z row by q (nj) elements */
    addq    $1, %rbp
    jmp     .p1_k_loop

.p1_k_done:
    addq    %rsi, %r13          /* advance X row by q (nj) */
    imulq   %rdx, %rax          /* rax = nk (r) */
    leaq    (%r14,%rax,8), %r14 /* advance Y row by r (nk) elements */
    addq    $1, %rbx
    jmp     .p1_row_loop

.p1_done:

    /* ============================================================
     * Product 2: F = C * D   (p=nj, r=nm, q=nl)
     *   X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
     *   p in rsi, r in r8, q in rcx
     * ============================================================ */
    movq    %rcx, %r10          /* q = nl */
    andq    $-4, %r10
    movq    72(%rsp), %r13      /* r13 = current row of X (F) */
    movq    80(%rsp), %r14      /* r14 = current row of Y (C) */
    movq    88(%rsp), %r12      /* r12 = base of Z (D) */
    xorq    %rbx, %rbx          /* i = 0 */

.p2_row_loop:
    cmpq    %rsi, %rbx          /* i < nj ? */
    jge     .p2_done

    /* Zero row i of F (length q = nl) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.p2_zero_vec:
    cmpq    %r10, %rax
    jge     .p2_zero_sca
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p2_zero_vec
.p2_zero_sca:
    cmpq    %rcx, %rax
    jge     .p2_zero_done
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p2_zero_sca
.p2_zero_done:

    movq    %r12, %r15          /* r15 = current row of Z (D) */
    xorq    %rbp, %rbp          /* k = 0 */

.p2_k_loop:
    cmpq    %r8, %rbp           /* k < nm ? */
    jge     .p2_k_done

    /* Broadcast C[i*nm + k] into ymm0 */
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vectorized j loop (step 4) */
    xorq    %rax, %rax
.p2_j_vec:
    cmpq    %r10, %rax
    jge     .p2_j_sca
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p2_j_vec

.p2_j_sca:
    cmpq    %rcx, %rax
    jge     .p2_j_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p2_j_sca

.p2_j_done:
    addq    %rcx, %r15          /* advance Z row by q (nl) elements */
    addq    $1, %rbp
    jmp     .p2_k_loop

.p2_k_done:
    addq    %rcx, %r13          /* advance X row by q (nl) */
    imulq   %r8, %rax           /* rax = nm (r) */
    leaq    (%r14,%rax,8), %r14 /* advance Y row by r (nm) elements */
    addq    $1, %rbx
    jmp     .p2_row_loop

.p2_done:

    /* ============================================================
     * Product 3: G = E * F   (p=ni, r=nj, q=nl)
     *   X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
     *   p in rdi, r in rsi, q in rcx
     * ============================================================ */
    movq    %rcx, %r10          /* q = nl */
    andq    $-4, %r10
    movq    96(%rsp), %r13      /* r13 = current row of X (G) */
    movq    %r9, %r14           /* r14 = current row of Y (E) */
    movq    72(%rsp), %r12      /* r12 = base of Z (F) */
    xorq    %rbx, %rbx          /* i = 0 */

.p3_row_loop:
    cmpq    %rdi, %rbx          /* i < ni ? */
    jge     .p3_done

    /* Zero row i of G (length q = nl) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.p3_zero_vec:
    cmpq    %r10, %rax
    jge     .p3_zero_sca
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p3_zero_vec
.p3_zero_sca:
    cmpq    %rcx, %rax
    jge     .p3_zero_done
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p3_zero_sca
.p3_zero_done:

    movq    %r12, %r15          /* r15 = current row of Z (F) */
    xorq    %rbp, %rbp          /* k = 0 */

.p3_k_loop:
    cmpq    %rsi, %rbp          /* k < nj ? */
    jge     .p3_k_done

    /* Broadcast E[i*nj + k] into ymm0 */
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vectorized j loop (step 4) */
    xorq    %rax, %rax
.p3_j_vec:
    cmpq    %r10, %rax
    jge     .p3_j_sca
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p3_j_vec

.p3_j_sca:
    cmpq    %rcx, %rax
    jge     .p3_j_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p3_j_sca

.p3_j_done:
    addq    %rcx, %r15          /* advance Z row by q (nl) elements */
    addq    $1, %rbp
    jmp     .p3_k_loop

.p3_k_done:
    addq    %rcx, %r13          /* advance X row by q (nl) */
    imulq   %rsi, %rax          /* rax = nj (r) */
    leaq    (%r14,%rax,8), %r14 /* advance Y row by r (nj) elements */
    addq    $1, %rbx
    jmp     .p3_row_loop

.p3_done:

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
