/* bicg: s[j] += r[i]*A[i*m+j]; q[i] += A[i*m+j]*p[j], with s zeroed, q computed */
    .text
    .globl  bicg
    .type   bicg, @function

/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r */

bicg:
    /* fetch 7th argument (r) before pushing callee-saved regs */
    mov     r10, [rsp + 8]

    push    rbx
    push    r12
    push    r13

    /* ymm15 = zeros (used to clear s) */
    vpxor   xmm15, xmm15, xmm15

    /* ---- zero s[0..m-1] : vector part, 4 doubles per iteration ---- */
    mov     r13, rcx            /* temp pointer into s */
    mov     rax, rdi
    shr     rax, 2              /* m / 4 chunks */
.Lzerovec:
    test    rax, rax
    jz      .Lzerotail
    vmovupd [r13], ymm15
    add     r13, 32
    dec     rax
    jnz     .Lzerovec
.Lzerotail:
    mov     rax, rdi
    and     rax, 3              /* remainder count */
    jz      .Lzerodone
.Lzerotail_loop:
    vmovsd  [r13], xmm15        /* store one 0.0 */
    add     r13, 8
    dec     rax
    jnz     .Lzerotail_loop
.Lzerodone:

    mov     rbx, rsi            /* rbx = i loop counter (n) */
    mov     r12, rdx            /* r12 = pointer to current row of A */

.Liloop:
    test    rbx, rbx
    jz      .Ldone

    /* ymm1 = r[i] broadcast to all lanes */
    vbroadcastsd ymm1, qword ptr [r10]

    vpxor   xmm4, xmm4, xmm4    /* ymm4: vector accumulator for q[i] */
    vpxor   xmm6, xmm6, xmm6    /* xmm6: scalar accumulator (remainder) for q[i] */

    mov     r13, rdi            /* r13 = j counter = m */

    /* ---- vector inner loop: 4 j's at a time ---- */
.Ljvec:
    cmp     r13, 4
    jl      .Ljsca
    vmovupd ymm0, [r12]             /* A[i*m+j .. +3] */
    vmulpd  ymm2, ymm1, ymm0        /* r[i] * A */
    vaddpd  ymm2, ymm2, [rcx]       /* s[j..] + r[i]*A */
    vmovupd [rcx], ymm2             /* store s[j..] */
    vmulpd  ymm3, ymm0, [r9]        /* A * p[j..] */
    vaddpd  ymm4, ymm4, ymm3        /* accumulate into q[i] */
    add     r12, 32
    add     rcx, 32
    add     r9, 32
    sub     r13, 4
    jnz     .Ljvec

    /* ---- scalar remainder loop ---- */
.Ljsca:
    test    r13, r13
    jz      .Ljdone
.Ljsca_loop:
    vmovsd  xmm2, [r12]             /* a = A[i*m+j] */
    vmulsd  xmm3, xmm1, xmm2        /* r[i] * a   (low lane of xmm1 = r[i]) */
    vaddsd  xmm3, xmm3, [rcx]       /* s[j] + r[i]*a */
    vmovsd  [rcx], xmm3             /* s[j] = ... */
    vmulsd  xmm7, xmm2, [r9]        /* a * p[j] */
    vaddsd  xmm6, xmm6, xmm7        /* accumulate into q[i] */
    add     r12, 8
    add     rcx, 8
    add     r9, 8
    dec     r13
    jnz     .Ljsca_loop

.Ljdone:
    /* q[i] = horizontal_sum(ymm4) + xmm6 */
    vextractf128 xmm2, ymm4, 1      /* high 128 bits of accumulator */
    vaddpd  xmm2, xmm2, xmm4        /* pair lanes */
    vunpckhpd xmm3, xmm2, xmm2      /* xmm3 = lane 1 of xmm2 */
    vaddsd  xmm2, xmm2, xmm3
    vaddsd  xmm2, xmm2, xmm6        /* add scalar remainder */
    vmovsd  [r8], xmm2              /* q[i] = ... */

    /* rewind s and p pointers by m doubles (they exactly traversed one row) */
    mov     rax, rdi
    shl     rax, 3
    sub     rcx, rax
    sub     r9,  rax

    /* next row / next q / next r */
    add     r10, 8
    add     r8, 8
    dec     rbx
    jnz     .Liloop

.Ldone:
    vzeroupper
    pop     r13
    pop     r12
    pop     rbx
    ret

    .size   bicg, . - bicg
