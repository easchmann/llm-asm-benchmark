/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   for (i = 0; i < m; i++) s[i] = 0.0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0.0;
 *       for (j = 0; j < m; j++) {
 *           s[j] += r[i] * A[i*m + j];
 *           q[i] += A[i*m + j] * p[j];
 *       }
 *   }
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX/AVX2 instructions only (no AVX-512), no function calls.
 *
 * Arguments on entry:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 * After the 6 pushes below (48 bytes), the 7th argument r is at 56(%rsp).
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* callee-saved working registers */
    mov     %rdi, %rbx           /* rbx = m                                */
    mov     %rcx, %r12           /* r12 = s (base)                         */
    mov     %r8,  %r15           /* r15 = q (base)                         */
    mov     %r9,  %r13           /* r13 = p (base)                         */
    mov     56(%rsp), %r14       /* r14 = r (7th argument on the stack)    */

    /* r10 = row stride in bytes = m * 8 */
    mov     %rbx, %r10
    shl     $3, %r10

    /* rbx = m & ~3  (number of elements handled by the vector loop)  */
    /* rbp = m & 3   (number of scalar tail elements)                 */
    and     $-4, %rbx
    mov     %rdi, %rbp
    and     $3, %rbp

    /* ---- zero s[0 .. m-1] ---- */
    vpxor   %xmm0, %xmm0, %xmm0  /* zero all of ymm0 */
    mov     %r12, %rcx
    mov     %rbx, %rax
    test    %rax, %rax
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jnz     .Lzero_vec
.Lzero_tail:
    test    %rbp, %rbp
    jz      .Lzero_done
    mov     %rbp, %rax
.Lzt:
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzt
.Lzero_done:

    /* ==================== main loop over rows ==================== */
.Lrow:
    /* broadcast r[i] into ymm0, advance r pointer */
    vbroadcastsd (%r14), %ymm0
    add     $8, %r14

    vxorpd  %ymm1, %ymm1, %ymm1  /* ymm1 = q[i] accumulator (4 lanes) */
    vxorpd  %xmm6, %xmm6, %xmm6  /* xmm6 = scalar tail q accumulator  */

    /* reset per-row pointers */
    mov     %r12, %rcx           /* rcx = &s[0]                          */
    mov     %r13, %r9            /* r9  = &p[0]                          */
    mov     %rdx, %r11           /* r11 = &A[i*m + 0] (current A row)    */

    /* ---- vector loop: 4 elements of j at a time ---- */
    mov     %rbx, %rax
    test    %rbx, %rbx
    jz      .Lvec_done
.Lvec:
    vmovupd (%r11), %ymm2        /* A[i*m+j .. j+3]                      */
    vmovupd (%rcx), %ymm3        /* s[j .. j+3]                          */
    vmulpd  %ymm2, %ymm0, %ymm5  /* ymm5 = r[i] * A[...]                 */
    vaddpd  %ymm5, %ymm3, %ymm3  /* s[...] += ymm5                       */
    vmovupd %ymm3, (%rcx)
    vmovupd (%r9), %ymm4         /* p[j .. j+3]                          */
    vmulpd  %ymm4, %ymm2, %ymm5  /* ymm5 = A[...] * p[...]               */
    vaddpd  %ymm5, %ymm1, %ymm1  /* q accumulator += ymm5                */
    add     $32, %rcx
    add     $32, %r9
    add     $32, %r11
    sub     $4, %rax
    jnz     .Lvec
.Lvec_done:

    /* ---- scalar tail: (m & 3) remaining elements ---- */
    test    %rbp, %rbp
    jz      .Lqstore
    mov     %rbp, %rax
.Ltail:
    vmovsd  (%r11), %xmm2        /* A[i*m+j]                             */
    vmovsd  (%rcx), %xmm3        /* s[j]                                 */
    vmulsd  %xmm2, %xmm0, %xmm5  /* r[i] * A[i*m+j]                      */
    vaddsd  %xmm5, %xmm3, %xmm3  /* s[j] += ...                          */
    vmovsd  %xmm3, (%rcx)
    vmovsd  (%r9), %xmm4         /* p[j]                                 */
    vmulsd  %xmm4, %xmm2, %xmm5  /* A[i*m+j] * p[j]                      */
    vaddsd  %xmm5, %xmm6, %xmm6  /* tail q accumulator += ...            */
    add     $8, %rcx
    add     $8, %r9
    add     $8, %r11
    dec     %rax
    jnz     .Ltail
.Lqstore:

    /* ---- horizontal sum of the 4-lane q accumulator + tail, store q[i] ---- */
    vextractf128 $1, %ymm1, %xmm2      /* xmm2 = (a2, a3)                */
    vaddpd   %xmm2, %xmm1, %xmm1       /* xmm1 = (a0+a2, a1+a3)          */
    vhaddpd  %xmm1, %xmm1, %xmm1       /* xmm1[63:0] = vector part total */
    vaddsd   %xmm6, %xmm1, %xmm1       /* add scalar tail contributions  */
    vmovsd   %xmm1, (%r15)

    /* advance q pointer and A row pointer */
    add     $8, %r15
    add     %r10, %rdx
    dec     %rsi
    jnz     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, . - bicg
