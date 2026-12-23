/*
 * gesummv.S -- y = alpha*A*x + beta*B*x  (with tmp[i] = (A*x)[i])
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 (assigned by argument position):
 *   n -> %rdi   alpha -> %xmm0   beta -> %xmm1
 *   A -> %rsi   B     -> %rdx     tmp  -> %rcx
 *   x -> %r8    y     -> %r9
 *
 * Per row i:
 *   tmp[i] = sum_j A[i][j]*x[j]
 *   y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
 *
 * Inner loop: AVX (256-bit), 8 doubles per iteration, two independent
 * 4-lane accumulators per matrix.  Remainder (n mod 8):
 *   - when bit 2 of n is set, one extra 4-wide chunk is processed; the
 *     chunks are loaded with 128-bit VEX moves, which zero the upper
 *     128 bits, so the corresponding YMM holds [chunk, 0] and can be
 *     folded lane-wise into the 256-bit accumulators (this avoids all
 *     aligned-memory-operand and xmm/ymm-mixing pitfalls),
 *   - then up to 3 elements are done in a scalar loop.
 *
 * Every accumulator lane only ever accumulates columns c with c%4 == lane,
 * so the lane-wise horizontal reduction adds every product exactly once.
 * All vector memory accesses use unaligned forms; scalar accesses have no
 * alignment requirement.
 */

    .text
    .globl  gesummv
    .p2align 4
    .type   gesummv, @function
gesummv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---- constants derived from n (n is in %rdi on entry) ---- */
    mov     %rdi, %r13              /* r13 = n                              */
    mov     %rdi, %r14
    shl     $3, %r14                /* r14 = 8n = row stride in bytes       */
    mov     %rdi, %r15
    shr     $3, %r15                /* r15 = floor(n/8) 8-wide blocks       */
    mov     %rdi, %r12
    and     $3, %r12                /* r12 = n & 3 (scalar tail length)     */

    /* ---- per-row bases / walkers ---- */
    mov     %rsi, %r10              /* r10 = current A row                  */
    mov     %rdx, %r11              /* r11 = current B row                  */
    mov     %rcx, %rbx              /* rbx = walks tmp                      */
    mov     %r9,  %rbp              /* rbp = walks y                        */
    /* %r8 = x (same for every row), %xmm0 = alpha, %xmm1 = beta        */

    mov     %r13, %rcx              /* rcx = rows remaining                 */
    test    %rcx, %rcx
    je      .Ldone

    .p2align 4
.Lrow:
    vxorpd  %ymm2,  %ymm2,  %ymm2   /* dotA acc, "even chunk" bank          */
    vxorpd  %ymm3,  %ymm3,  %ymm3   /* dotA acc, "odd chunk" bank           */
    vxorpd  %ymm4,  %ymm4,  %ymm4   /* dotB acc, "even chunk" bank          */
    vxorpd  %ymm5,  %ymm5,  %ymm5   /* dotB acc, "odd chunk" bank           */
    vxorpd  %ymm12, %ymm12, %ymm12  /* scalar-tail accumulator (A)          */
    vxorpd  %ymm13, %ymm13, %ymm13  /* scalar-tail accumulator (B)          */

    mov     %r10, %rsi              /* walking pointer into A row           */
    mov     %r11, %rdx              /* walking pointer into B row           */
    mov     %r8,  %rdi              /* walking pointer into x               */

    /* ---- main vector loop: 8 doubles per iteration ---- */
    mov     %r15, %rax
    test    %rax, %rax
    je      .Lno8
    .p2align 4
.L8:
    vmovupd (%rdi), %ymm8           /* x[j .. j+3]                          */
    vmovupd (%rsi), %ymm9           /* A[i][j .. j+3]                       */
    vmulpd  %ymm8, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm2, %ymm2

    vmovupd (%rdx), %ymm9           /* B[i][j .. j+3]                       */
    vmulpd  %ymm8, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm4, %ymm4

    vmovupd 32(%rdi), %ymm8         /* x[j+4 .. j+7]                        */
    vmovupd 32(%rsi), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3

    vmovupd 32(%rdx), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5

    add     $64, %rsi
    add     $64, %rdx
    add     $64, %rdi
    dec     %rax
    jnz     .L8
.Lno8:

    /* ---- one leftover 4-wide chunk (when (n & 4) != 0) ----
     * 128-bit VEX loads zero the upper 128 bits of the destination
     * register, so ymm10/ymm11 = [chunk, 0]; full 256-bit mul/add then
     * folds the chunk lane-wise into lanes 0..3 of the accumulators
     * (upper lanes receive zeros, leaving them unchanged).
     */
    test    $4, %r13
    je      .Lno4
    vmovupd (%rdi), %xmm10          /* ymm10 = [x[8V..8V+3], 0]             */
    vmovupd (%rsi), %xmm11          /* ymm11 = [A chunk, 0]                 */
    vmulpd  %ymm10, %ymm11, %ymm11  /* ymm11 = [A*x (4 lanes), 0]           */
    vaddpd  %ymm11, %ymm2, %ymm2

    vmovupd (%rdx), %xmm11          /* ymm11 = [B chunk, 0]                 */
    vmulpd  %ymm10, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm4, %ymm4

    add     $32, %rsi
    add     $32, %rdx
    add     $32, %rdi
.Lno4:

    /* ---- scalar tail for the remaining (n & 3) elements ---- */
    mov     %r12, %rax
    test    %rax, %rax
    je      .Lnotail
    .p2align 4
.Ltail:
    vmovsd  (%rdi), %xmm7           /* x[j]                                 */
    vmovsd  (%rsi), %xmm6           /* A[i][j]                              */
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm12, %xmm12
    vmovsd  (%rdx), %xmm6           /* B[i][j]                              */
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm13, %xmm13
    add     $8, %rsi
    add     $8, %rdx
    add     $8, %rdi
    dec     %rax
    jnz     .Ltail
.Lnotail:

    /* ---- horizontal reduction (A) ---- */
    vaddpd  %ymm3, %ymm2, %ymm2     /* combine both banks lane-wise         */
    vextractf128 $1, %ymm2, %xmm6   /* xmm6 = lanes 2,3                     */
    vaddpd  %xmm6, %xmm2, %xmm2     /* lanes = [S0+S2, S1+S3]               */
    vhaddpd %xmm2, %xmm2, %xmm2     /* both halves = dotA (loop range)      */
    vaddsd  %xmm12, %xmm2, %xmm2    /* += scalar-tail sum                   */

    /* ---- horizontal reduction (B) ---- */
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm13, %xmm4, %xmm4

    /* ---- tmp[i] and y[i] ---- */
    vmovsd  %xmm2, (%rbx)           /* tmp[i] = sum_j A[i][j]*x[j]          */
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * tmp[i]                       */
    vmulsd  %xmm1, %xmm4, %xmm4     /* beta  * sum_j B[i][j]*x[j]           */
    vaddsd  %xmm4, %xmm2, %xmm2     /* alpha*tmp[i] + beta*sumB             */
    vmovsd  %xmm2, (%rbp)           /* y[i]                                 */

    add     %r14, %r10              /* advance to next A row                */
    add     %r14, %r11              /* advance to next B row                */
    add     $8, %rbx                /* next tmp element                     */
    add     $8, %rbp                /* next y element                       */
    dec     %rcx
    jnz     .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
