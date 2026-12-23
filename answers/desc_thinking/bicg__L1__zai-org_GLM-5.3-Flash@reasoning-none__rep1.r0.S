/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * BiCG kernel (PolyBench style), x86-64 Linux, GNU assembler, AT&T syntax.
 *
 *   zero s[0..m)
 *   for i in [0, n):
 *       q[i]  = sum_j A[i*m + j] * p[j]
 *       s[j] += r[i] * A[i*m + j]  for all j
 *
 * System V AMD64 arguments:
 *   rdi = m   rsi = n   rdx = A   rcx = s   r8 = q   r9 = p
 *   [rsp+8] = r (7th argument, on the stack)
 *
 * Per row i the dot product (into q[i]) and the AXPY update of s are
 * fused into a single sweep over the row.  Uses only AVX (128/256-bit
 * VEX instructions); no FMA3, no AVX-512.
 */

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4

bicg:
    push    %r15
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    /* 7th argument (const double *r): 8(%rsp) at entry, 48(%rsp) after 5 pushes */
    mov     48(%rsp), %r15

    mov     %rdi, %rbx              /* rbx = m                          */
    mov     %rsi, %r13              /* r13 = n (remaining rows)         */
    mov     %rdx, %r12              /* r12 = A (base of current row)    */
    mov     %r9,  %r11              /* r11 = p                          */
    /* rcx = s (base) and r8 = q (store pointer) are kept as passed */

    /* ---------- s[0..m) = 0 ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rbx, %rdi              /* element counter                  */
    mov     %rcx, %rsi              /* running pointer                  */
.Lzero_vec:
    cmp     $4, %rdi
    jb      .Lzero_scalar
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    sub     $4, %rdi
    jmp     .Lzero_vec
.Lzero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    test    %rdi, %rdi
    jz      .Lzero_done
.Lzero_next:
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    dec     %rdi
    jnz     .Lzero_next
.Lzero_done:

    /* ---------- one iteration per row i: q[i] = A[i,:] . p ;  s += r[i]*A[i,:] ---------- */
    test    %r13, %r13
    jz      .Ldone
.Lrows:
    vbroadcastsd (%r15), %ymm4      /* ymm4 = r[i] in every lane        */
    add     $8, %r15

    vxorpd  %ymm0, %ymm0, %ymm0     /* dot-product accumulators         */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm8, %xmm8, %xmm8     /* scalar accumulator for tail      */

    mov     %r12, %rax              /* working pointer: row of A        */
    mov     %r11, %rdx              /* working pointer: p               */
    mov     %rcx, %rsi              /* working pointer: s               */
    mov     %rbx, %r14              /* j = m                            */

    /* --- 16 doubles per iteration, 4 chunks of 4 --- */
.Lmain16:
    cmp     $16, %r14
    jb      .Lmain4

    vmovupd (%rax), %ymm5           /* a0                               */
    vmovupd 32(%rax), %ymm9         /* a1                               */
    vmovupd 64(%rax), %ymm10        /* a2                               */
    vmovupd 96(%rax), %ymm11        /* a3                               */
    vmovupd (%rdx), %ymm6           /* p0                               */
    vmovupd 32(%rdx), %ymm12        /* p1                               */
    vmovupd 64(%rdx), %ymm13        /* p2                               */
    vmovupd 96(%rdx), %ymm14        /* p3                               */

    /* dot: acc += a*p */
    vmulpd  %ymm6, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm12, %ymm9, %ymm12
    vaddpd  %ymm12, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm10, %ymm13
    vaddpd  %ymm13, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm11, %ymm14
    vaddpd  %ymm14, %ymm3, %ymm3

    /* a *= r[i] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm9, %ymm9
    vmulpd  %ymm4, %ymm10, %ymm10
    vmulpd  %ymm4, %ymm11, %ymm11

    /* s += a */
    vmovupd (%rsi), %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%rsi)
    vmovupd 32(%rsi), %ymm7
    vaddpd  %ymm9, %ymm7, %ymm7
    vmovupd %ymm7, 32(%rsi)
    vmovupd 64(%rsi), %ymm7
    vaddpd  %ymm10, %ymm7, %ymm7
    vmovupd %ymm7, 64(%rsi)
    vmovupd 96(%rsi), %ymm7
    vaddpd  %ymm11, %ymm7, %ymm7
    vmovupd %ymm7, 96(%rsi)

    add     $128, %rax
    add     $128, %rdx
    add     $128, %rsi
    sub     $16, %r14
    jmp     .Lmain16

    /* --- 4 doubles per iteration --- */
.Lmain4:
    cmp     $4, %r14
    jb      .Ltail

    vmovupd (%rax), %ymm5
    vmovupd (%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%rsi), %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%rsi)

    add     $32, %rax
    add     $32, %rdx
    add     $32, %rsi
    sub     $4, %r14
    jmp     .Lmain4

    /* --- remainder < 4 elements, scalar --- */
.Ltail:
    test    %r14, %r14
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rax), %xmm5
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm6     /* A[j] * p[j]                      */
    vaddsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm5, %xmm5     /* A[j] * r[i]                      */
    vmovsd  (%rsi), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6     /* s[j] += ...                      */
    vmovsd  %xmm6, (%rsi)

    add     $8, %rax
    add     $8, %rdx
    add     $8, %rsi
    dec     %r14
    jnz     .Ltail_loop

    /* --- horizontal sum of dot accumulators -> q[i] --- */
.Lreduce:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)            /* q[i]                             */
    add     $8, %r8

    lea     (%r12,%rbx,8), %r12     /* advance A to the next row        */
    dec     %r13
    jnz     .Lrows

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %r15
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
