/* ============================================================================
 * heat3d — 3D heat equation stencil (two passes per time step)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For every time step:
 *   B = stencil(A); A = stencil(B)
 * with stencil (per (i,j,k), 1 <= i,j,k <= n-2):
 *   x = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *     + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *     + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *     + A[i][j][k];
 * from the array being read into the array being written.  Boundary elements
 * of both arrays are never written.
 *
 * The inner k loop is vectorized with AVX (4 doubles per iteration) using the
 * exact same operation order and rounding as the C expression (no FMA), so
 * results are bit-identical to the scalar C code; a scalar tail loop handles
 * (n-2) % 4 remaining k values.  Row neighbours are addressed with register
 * strides (r12 = 8n, r14 = 8n^2, and their negatives), so any runtime n works.
 * ========================================================================== */

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    /* save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp           /* [rsp]=vec_iters  [rsp+8]=tail  [rsp+16]=inner */

    /* ---------------- integer constants (byte strides) ---------------- */
    mov     %rdi, %rbx          /* rbx = tsteps */
    mov     %rsi, %r12
    shl     $3, %r12            /* r12 = 8n      (stride between j rows)   */
    mov     %r12, %r13
    neg     %r13                /* r13 = -8n                                */
    mov     %r12, %r14
    imul    %rsi, %r14          /* r14 = 8n^2    (stride between i planes)  */
    mov     %r14, %r15
    neg     %r15                /* r15 = -8n^2                              */

    /* rdi = pass-0 source (A), rbp = pass-0 destination (B) */
    mov     %rdx, %rdi
    mov     %rcx, %rbp
    add     %rbx, %rbx          /* two passes per time step */

    /* SIMD constants */
    vmovupd .Lc_two(%rip), %ymm8        /* 2.0   x 4 */
    vmovupd .Lc_inv8(%rip), %ymm9       /* 0.125 x 4 */

/* ===================== one full pass: (rsp ptr) src -> dst ============== */
.Lpass:
    /* inner = n-2; vec_iters = inner/4; tail = inner&3 */
    mov     %r12, %rcx
    shr     $3, %rcx            /* n */
    sub     $2, %rcx            /* inner = n-2 */
    mov     %rcx, 16(%rsp)
    mov     %rcx, %rsi
    shr     $2, %rsi
    mov     %rsi, (%rsp)        /* vector-loop iterations */
    mov     %rcx, %rdx
    and     $3, %rdx
    mov     %rdx, 8(%rsp)       /* scalar-tail iterations */

    lea     (%rdi,%r14), %r8    /* r8 = &src[1][0][0]  */
    lea     (%rbp,%r14), %r9    /* r9 = &dst[1][0][0]  */
    mov     %rcx, %rax          /* i-loop counter = inner */

    .p2align 4, 0x90
.Li_loop:
    lea     8(%r8,%r12), %r10   /* r10 = &src[i][1][1]  (current center) */
    lea     8(%r9,%r12), %r11   /* r11 = &dst[i][1][1]                  */
    mov     16(%rsp), %rcx      /* j-loop counter = inner */

    .p2align 4, 0x90
.Lj_loop:
    /* -------- vector part: 4 consecutive k values per iteration -------- */
    mov     (%rsp), %rsi
    test    %rsi, %rsi
    je      .Lvec_done
    .p2align 4, 0x90
.Lvec_loop:
    vmovupd (%r10), %ymm0          /* C            = A[i][j][k .. k+3]   */
    vmovupd 8(%r10), %ymm1         /* A[.][.][k+1..k+4]                  */
    vmovupd -8(%r10), %ymm2        /* A[.][.][k-1..k+2]                  */
    vmovupd (%r10,%r12), %ymm3     /* A[i][j+1][k..k+3]                  */
    vmovupd (%r10,%r13), %ymm4     /* A[i][j-1][k..k+3]                  */
    vmovupd (%r10,%r14), %ymm5     /* A[i+1][j][k..k+3]                  */
    vmovupd (%r10,%r15), %ymm6     /* A[i-1][j][k..k+3]                  */
    vmulpd  %ymm8, %ymm0, %ymm7    /* 2*C                                */
    vsubpd  %ymm7, %ymm5, %ymm5    /* (A[i+1] - 2C)                      */
    vaddpd  %ymm6, %ymm5, %ymm5    /* ... + A[i-1]        -> Ti          */
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3    /* -> Tj                              */
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1    /* -> Tk                              */
    vmulpd  %ymm9, %ymm5, %ymm5    /* 0.125*Ti                           */
    vmulpd  %ymm9, %ymm3, %ymm3    /* 0.125*Tj                           */
    vaddpd  %ymm3, %ymm5, %ymm5    /* 0.125*Ti + 0.125*Tj                */
    vmulpd  %ymm9, %ymm1, %ymm1    /* 0.125*Tk                           */
    vaddpd  %ymm1, %ymm5, %ymm5    /* + 0.125*Tk                         */
    vaddpd  %ymm0, %ymm5, %ymm5    /* + C                                */
    vmovupd %ymm5, (%r11)
    add     $32, %r10
    add     $32, %r11
    dec     %rsi
    jne     .Lvec_loop
.Lvec_done:
    /* -------- scalar tail: remaining (inner % 4) k values -------------- */
    mov     8(%rsp), %rdx
    test    %rdx, %rdx
    je      .Lscal_done
    .p2align 4, 0x90
.Lscal_loop:
    vmovsd  (%r10), %xmm0          /* C        */
    vmovsd  8(%r10), %xmm1         /* A[k+1]   */
    vmovsd  -8(%r10), %xmm2        /* A[k-1]   */
    vmovsd  (%r10,%r12), %xmm3     /* A[j+1]   */
    vmovsd  (%r10,%r13), %xmm4     /* A[j-1]   */
    vmovsd  (%r10,%r14), %xmm5     /* A[i+1]   */
    vmovsd  (%r10,%r15), %xmm6     /* A[i-1]   */
    vmulsd  %xmm8, %xmm0, %xmm7    /* 2*C      */
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5    /* Ti       */
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3    /* Tj       */
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1    /* Tk       */
    vmulsd  %xmm9, %xmm5, %xmm5    /* 0.125*Ti */
    vmulsd  %xmm9, %xmm3, %xmm3    /* 0.125*Tj */
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm9, %xmm1, %xmm1    /* 0.125*Tk */
    vaddsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm0, %xmm5, %xmm5    /* + C      */
    vmovsd  %xmm5, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %rdx
    jne     .Lscal_loop
.Lscal_done:
    /* after both loops r10/r11 point at (x[i][j][n-1]); +16 bytes is exactly
       (x[i][j+1][1]) — two skipped doubles (k=n-1 of this row, k=0 skipped) */
    add     $16, %r10
    add     $16, %r11
    dec     %rcx
    jne     .Lj_loop

    add     %r14, %r8           /* r8 = &src[i+1][0][0] */
    add     %r14, %r9           /* r9 = &dst[i+1][0][0] */
    dec     %rax
    jne     .Li_loop

    xchg    %rdi, %rbp          /* swap source/destination for second pass */
    dec     %rbx
    jne     .Lpass

    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .balign 32
.Lc_two:
    .double 2.0, 2.0, 2.0, 2.0
    .balign 32
.Lc_inv8:
    .double 0.125, 0.125, 0.125, 0.125
