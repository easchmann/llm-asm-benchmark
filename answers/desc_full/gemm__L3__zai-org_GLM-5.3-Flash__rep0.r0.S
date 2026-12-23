/*  gemm(ni, nj, nk, alpha, beta, C, A, B)
 *
 *  C := alpha * A*B + beta*C
 *
 *  A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 *
 *  Strategy:
 *    1. Scale every element of C by beta (single sweep over contiguous memory).
 *    2. For each row i of A and each k, broadcast alpha*A[i][k] and add its
 *       scaled product with row k of B into row i of C (both rows of B and C
 *       are contiguous along j, so the inner loop is a clean 4-wide AVX loop
 *       with a scalar tail).
 *
 *  GNU assembler, AT&T syntax, System V AMD64, no calls, no AVX-512.
 */

    .text
    .globl  gemm
    .type   gemm, @function

gemm:
    /* Save callee-saved registers we use */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp               /* scratch slots: beta at 0, alpha at 8 */

    /* Move arguments out of the way:
       rdi = ni (kept), rbp = nj, r12 = nk, r13 = C, r14 = A, r15 = B */
    mov     %rsi, %rbp
    mov     %rdx, %r12
    mov     %rcx, %r13
    mov     %r8,  %r14
    mov     %r9,  %r15

    vmovsd  %xmm1, (%rsp)           /* save beta  */
    vmovsd  %xmm0, 8(%rsp)          /* save alpha */

/* ------------------------------------------------------------------ */
/* Phase 1: scale all of C by beta                                     */
/* ------------------------------------------------------------------ */
    mov     %rdi, %rax              /* total elements = ni*nj */
    imul    %rbp, %rax
    test    %rax, %rax
    jz      .Lscale_done

    vmovsd  (%rsp), %xmm2
    vbroadcastsd %xmm2, %ymm2       /* ymm2 = {beta,beta,beta,beta} */

    mov     %r13, %rcx              /* walk C */
.Lscale_vec:
    cmp     $4, %rax
    jl      .Lscale_tail
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Lscale_vec
.Lscale_tail:
    test    %rax, %rax
    jz      .Lscale_done
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    add     $8, %rcx
    dec     %rax
    jmp     .Lscale_tail
.Lscale_done:

/* ------------------------------------------------------------------ */
/* Phase 2: C[i][j] += alpha * A[i][k] * B[k][j]                       */
/* ------------------------------------------------------------------ */
    mov     %r13, %r10              /* r10 = pointer to start of row i of C */
    mov     %r14, %rax              /* rax = pointer to start of row i of A */
    xor     %ebx, %ebx              /* rbx = i */

.Li_loop:
    xor     %esi, %esi              /* rsi = k */
.Lk_loop:
    /* load A[i][k], scale by alpha, broadcast to all 4 lanes */
    vmovsd  (%rax,%rsi,8), %xmm3
    vmulsd  8(%rsp), %xmm3, %xmm3   /* a = alpha * A[i][k] */
    vbroadcastsd %xmm3, %ymm4

    /* r8 = &B[k][0] = B + k*nj */
    mov     %rbp, %r11
    imul    %rsi, %r11
    lea     (%r15,%r11,8), %r8

    /* r9 = &C[i][0], r11 = j counter = nj */
    mov     %r10, %r9
    mov     %rbp, %r11

.Lj_vec:                            /* 4-wide AVX main loop over j */
    cmp     $4, %r11
    jl      .Lj_tail
    vmovupd (%r9), %ymm5
    vmulpd  (%r8), %ymm4, %ymm6     /* a * B[k][j..j+3] */
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r9)
    add     $32, %r9
    add     $32, %r8
    sub     $4, %r11
    jmp     .Lj_vec

.Lj_tail:                           /* scalar remainder (0..3 elements) */
    test    %r11, %r11
    jz      .Lj_done
    vmovsd  (%r9), %xmm5
    vmulsd  (%r8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9)
    add     $8, %r9
    add     $8, %r8
    dec     %r11
    jmp     .Lj_tail

.Lj_done:
    inc     %rsi                    /* next k */
    cmp     %r12, %rsi
    jl      .Lk_loop

    /* advance to next row of A and C */
    lea     (%rax,%r12,8), %rax     /* A row += nk elements        */
    lea     (%r10,%rbp,8), %r10     /* C row += nj elements        */
    inc     %rbx                    /* next i */
    cmp     %rdi, %rbx
    jl      .Li_loop

    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemm, .-gemm
