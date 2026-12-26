/* void bicg(long m, long n, const double *A, double *s, double *q,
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
 * AVX2 fast path (4 doubles/iteration) with SSE2 fallback
 * (2 doubles/iteration), selected at runtime via CPUID/XGETBV.
 */

    .text
    .p2align 4
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* 7th argument (r) is at [rsp+8] on entry; after 5 pushes it is at
     * [rsp + 8 + 40] = [rsp+48]. */
    mov     48(%rsp), %r13          /* r13 = r pointer (advances 8/row) */

    /* Save arguments before CPUID (cpuid clobbers rax, rcx, rdx, rbx). */
    mov     %rcx, %r10              /* r10 = saved s base */
    mov     %rdx, %r14              /* r14 = A base / current row start   */
    mov     %rsi, %r12              /* r12 = outer row counter (n)        */
    /* rdi = m (kept alive), r8 = q, r9 = p base */

    /* ---- CPU feature detection: OSXSAVE + AVX + YMM state + AVX2 ---- */
    mov     $1, %eax
    cpuid
    and     $0x18000000, %ecx       /* bit27 OSXSAVE | bit28 AVX */
    cmp     $0x18000000, %ecx
    jne     .Lsse
    xor     %ecx, %ecx
    xgetbv                          /* XCR0 -> edx:eax */
    and     $0x6, %eax              /* XMM (bit1) and YMM (bit2) enabled */
    cmp     $0x6, %eax
    jne     .Lsse
    mov     $7, %eax
    xor     %ecx, %ecx
    cpuid
    test    $0x20, %ebx             /* AVX2 = EBX bit 5 */
    je      .Lsse

/* =====================  AVX2 path  ===================== */

    /* Phase A: zero s[0..m-1] */
    vpxor   %ymm7, %ymm7, %ymm7
    mov     %r10, %rsi              /* write pointer */
    mov     %rdi, %rcx
    shr     $2, %rcx                /* full 4-double chunks */
    je      .LzT
.LzV:
    vmovupd %ymm7, (%rsi)
    add     $32, %rsi
    dec     %rcx
    jne     .LzV
.LzT:
    mov     %rdi, %rcx
    and     $3, %rcx
    je      .LzD
.LzS:
    vmovsd  %xmm7, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jne     .LzS
.LzD:
    mov     %rdi, %rsi
    shl     $3, %rsi                /* rsi = row stride in bytes = 8*m */

    /* ---- outer row loop over i ---- */
.LrowA:
    vmovsd  (%r13), %xmm2           /* r[i] */
    add     $8, %r13
    vbroadcastsd %xmm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3     /* q[i] accumulator (4 lanes) */
    mov     %r10, %r15              /* rolling s pointer */
    mov     %r9,  %rbx              /* rolling p pointer */
    mov     %r14, %r11              /* row-local A pointer */

    mov     %rdi, %rcx
    shr     $2, %rcx
    je      .LtA
.LvA:
    vmovupd (%r15), %ymm0           /* s[j..j+3] */
    vmovupd (%r11), %ymm1           /* A[i][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm4     /* r[i]*A */
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r15)           /* store s */
    vmovupd (%rbx), %ymm5           /* p[j..j+3] */
    vmulpd  %ymm5, %ymm1, %ymm6     /* A*p */
    vaddpd  %ymm6, %ymm3, %ymm3     /* accumulate q[i] */
    add     $32, %r15
    add     $32, %rbx
    add     $32, %r11
    dec     %rcx
    jne     .LvA

.LtA:
    /* horizontal reduce ymm3 -> scalar in xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    mov     %rdi, %rcx
    and     $3, %rcx                /* scalar tail count */
    je      .LqA
.LsA:
    vmovsd  (%r11), %xmm1           /* A[i][j] */
    vmovsd  (%rbx), %xmm6           /* p[j] */
    vmulsd  %xmm6, %xmm1, %xmm6     /* A[i][j]*p[j] */
    vaddsd  %xmm6, %xmm3, %xmm3     /* q[i] += A*p */
    vmulsd  %xmm2, %xmm1, %xmm1     /* r[i]*A[i][j] */
    vmovsd  (%r15), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)           /* s[j] += r[i]*A */
    add     $8, %r15
    add     $8, %rbx
    add     $8, %r11
    dec     %rcx
    jne     .LsA

.LqA:
    vmovsd  %xmm3, (%r8)            /* q[i] */
    add     $8, %r8
    add     %rsi, %r14              /* advance to next row of A */
    dec     %r12
    jne     .LrowA
    vzeroupper
    jmp     .Lepi

/* =====================  SSE2 fallback path  ===================== */

.Lsse:
    /* Phase A: zero s[0..m-1] */
    pxor    %xmm7, %xmm7
    mov     %r10, %rsi
    mov     %rdi, %rcx
    shr     $1, %rcx                /* full 2-double chunks */
    je      .LzT2
.LzV2:
    movupd  %xmm7, (%rsi)
    add     $16, %rsi
    dec     %rcx
    jne     .LzV2
.LzT2:
    mov     %rdi, %rcx
    and     $1, %rcx
    je      .LzD2
.LzS2:
    movsd   %xmm7, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jne     .LzS2
.LzD2:
    mov     %rdi, %rsi
    shl     $3, %rsi                /* rsi = 8*m */

.LrowS:
    movsd   (%r13), %xmm2           /* r[i] */
    add     $8, %r13
    movlhps %xmm2, %xmm2            /* broadcast to both lanes */
    pxor    %xmm3, %xmm3            /* q[i] accumulator (2 lanes) */
    mov     %r10, %r15
    mov     %r9,  %rbx
    mov     %r14, %r11

    mov     %rdi, %rcx
    shr     $1, %rcx
    je      .LtS
.LvS:
    movupd  (%r15), %xmm0           /* s[j..j+1] */
    movupd  (%r11), %xmm1           /* A[i][j..j+1] */
    movapd  %xmm2, %xmm4
    mulpd   %xmm1, %xmm4            /* r[i]*A */
    addpd   %xmm4, %xmm0
    movupd  %xmm0, (%r15)           /* store s */
    movupd  (%rbx), %xmm5           /* p[j..j+1] */
    mulpd   %xmm5, %xmm1            /* A*p */
    addpd   %xmm1, %xmm3            /* accumulate q[i] */
    add     $16, %r15
    add     $16, %rbx
    add     $16, %r11
    dec     %rcx
    jne     .LvS

.LtS:
    /* horizontal reduce xmm3 -> scalar */
    movhlps %xmm3, %xmm4
    addsd   %xmm4, %xmm3

    mov     %rdi, %rcx
    and     $1, %rcx
    je      .LqS
.LsS:
    movsd   (%r11), %xmm1
    movsd   (%rbx), %xmm5
    mulsd   %xmm5, %xmm1            /* A[i][j]*p[j] */
    addsd   %xmm1, %xmm3            /* q[i] += A*p */
    movsd   (%r11), %xmm1
    mulsd   %xmm2, %xmm1            /* r[i]*A[i][j] */
    movsd   (%r15), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)           /* s[j] += r[i]*A */
    add     $8, %r15
    add     $8, %rbx
    add     $8, %r11
    dec     %rcx
    jne     .LsS

.LqS:
    movsd   %xmm3, (%r8)            /* q[i] */
    add     $8, %r8
    add     %rsi, %r14
    dec     %r12
    jne     .LrowS

.Lepi:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
