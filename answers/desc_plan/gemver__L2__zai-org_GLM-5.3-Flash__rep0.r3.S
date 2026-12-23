/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * Phase 2: x[j] += z[j];  then x[j] += beta * sum_i A[i][j]*y[i]
 *          (computed as x[j] += t_i * A[i][j], t_i = beta*y[i])
 * Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]
 *
 * GNU AS, AT&T syntax, System V x86-64. AVX/AVX2 + FMA3, no AVX-512.
 *
 * Register map:
 *   rdi = V (vector-part byte length, fixed)   r10 = 8n (row stride)
 *   r11 = w   r12 = x   r13 = y   r14 = n   r15 = A base
 *   rax = z (held from entry)                  rbp = current A row
 *   rbx = per-phase walking pointer            rdx = outer counter
 *   rsi = inner byte counter
 *   xmm0 = alpha (const), xmm1 = beta (const)  -- never written
 * Phase 1 only: rcx = v1, r8 = u2 walker, r9 = v2
 * Phase 3 only: xmm8 = scalar tail accumulator (kept separate from the
 *               ymm7 lane accumulator; using xmm7 directly would wipe
 *               its upper lanes because VEX.128 xmm-dest instructions
 *               zero bits 128..255).
 *
 * Stack args at entry (after return address at 0(%rsp)):
 * w = 8(%rsp), x = 16(%rsp), y = 24(%rsp), z = 32(%rsp).
 * After the 6 pushes (48 bytes) these are 56, 64, 72, 80 (%rsp).
 */
    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    /* Save callee-saved registers FIRST, before touching them.
       After these 6 pushes the stack args moved by 48 bytes. */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r14             /* r14 = n                        */
    movq    %rsi, %r15             /* r15 = A base                   */
    movq    %rdx, %rbx             /* rbx = u1 (rdx needed as scratch) */
    movq    56(%rsp), %r11         /* r11 = w                        */
    movq    64(%rsp), %r12         /* r12 = x                        */
    movq    72(%rsp), %r13         /* r13 = y                        */
    movq    80(%rsp), %rax         /* rax = z                        */
    movq    %r14, %r10
    shlq    $3, %r10               /* r10 = 8n : row stride in bytes */
    movq    %r14, %rdi
    andq    $-4, %rdi
    shlq    $3, %rdi               /* rdi = V = 8*(n & ~3) : vector part */

/* ================= Phase 1 : A += u1 v1^T + u2 v2^T =============== */
    movq    %r14, %rdx             /* rdx = outer counter (n..1)     */
    movq    %r15, %rbp             /* rbp = current A row            */
    /* rcx = v1, r8 = u2 (walks), r9 = v2, rbx = u1 (walks)          */
.Lp1row:
    vmovsd  (%rbx), %xmm2          /* u1[i]                          */
    vmovsd  (%r8), %xmm3           /* u2[i]                          */
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    addq    $8, %rbx
    addq    $8, %r8
    xorl    %esi, %esi             /* rsi = byte offset in row       */
.Lp1vec:
    cmpq    %rdi, %rsi
    jae     .Lp1tail
    vmovupd (%rbp,%rsi), %ymm4
    vmovupd (%rcx,%rsi), %ymm5
    vmovupd (%r9,%rsi), %ymm6
    vfmadd231pd %ymm5, %ymm2, %ymm4    /* A += u1[i]*v1[j]           */
    vfmadd231pd %ymm6, %ymm3, %ymm4    /* A += u2[i]*v2[j]           */
    vmovupd %ymm4, (%rbp,%rsi)
    addq    $32, %rsi
    jmp     .Lp1vec
.Lp1tail:
    cmpq    %r10, %rsi
    jae     .Lp1done
    vmovsd  (%rbp,%rsi), %xmm4
    vmovsd  (%rcx,%rsi), %xmm5
    vmovsd  (%r9,%rsi), %xmm6
    vfmadd231sd %xmm5, %xmm2, %xmm4
    vfmadd231sd %xmm6, %xmm3, %xmm4
    vmovsd  %xmm4, (%rbp,%rsi)
    addq    $8, %rsi
    jmp     .Lp1tail
.Lp1done:
    addq    %r10, %rbp
    decq    %rdx
    jnz     .Lp1row

/* ================= Phase 2 : x = beta A^T y + z =================== */
    /* first: x[j] += z[j] elementwise                               */
    movq    %r14, %rdx             /* outer count for the row loop   */
    xorl    %esi, %esi
.Lzvec:
    cmpq    %rdi, %rsi
    jae     .Lztail
    vmovupd (%r12,%rsi), %ymm4
    vaddpd  (%rax,%rsi), %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rsi)
    addq    $32, %rsi
    jmp     .Lzvec
.Lztail:
    cmpq    %r10, %rsi
    jae     .Lzdone
    vmovsd  (%r12,%rsi), %xmm4
    vaddsd  (%rax,%rsi), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rsi)
    addq    $8, %rsi
    jmp     .Lztail
.Lzdone:

    /* then: x[j] += t_i * A[i][j]  with  t_i = beta * y[i]          */
    movq    %r13, %rbx             /* rbx = y (walks)                */
    movq    %r15, %rbp             /* rbp = current A row            */
.Lp2row:
    vmovsd  (%rbx), %xmm2          /* y[i]                           */
    vmulsd  %xmm1, %xmm2, %xmm2    /* t = beta*y[i]  (xmm1 = beta)   */
    vbroadcastsd %xmm2, %ymm6
    addq    $8, %rbx
    xorl    %esi, %esi
.Lp2vec:
    cmpq    %rdi, %rsi
    jae     .Lp2tail
    vmovupd (%r12,%rsi), %ymm4     /* x chunk                        */
    vmovupd (%rbp,%rsi), %ymm5     /* A[i][j..] chunk (updated A)    */
    vfmadd231pd %ymm5, %ymm6, %ymm4    /* x += t * A                 */
    vmovupd %ymm4, (%r12,%rsi)
    addq    $32, %rsi
    jmp     .Lp2vec
.Lp2tail:
    cmpq    %r10, %rsi
    jae     .Lp2done
    vmovsd  (%r12,%rsi), %xmm4
    vmovsd  (%rbp,%rsi), %xmm5
    vfmadd231sd %xmm5, %xmm2, %xmm4
    vmovsd  %xmm4, (%r12,%rsi)
    addq    $8, %rsi
    jmp     .Lp2tail
.Lp2done:
    addq    %r10, %rbp
    decq    %rdx
    jnz     .Lp2row

/* ================= Phase 3 : w += alpha * A x ===================== */
    movq    %r14, %rdx
    movq    %r11, %rbx             /* rbx = w (walks)                */
    movq    %r15, %rbp             /* rbp = current A row            */
.Lp3row:
    vpxor   %xmm7, %xmm7, %xmm7    /* zero full ymm7 accumulator     */
    vpxor   %xmm8, %xmm8, %xmm8    /* zero scalar tail accumulator   */
    xorl    %esi, %esi
.Lp3vec:
    cmpq    %rdi, %rsi
    jae     .Lp3tail
    vmovupd (%rbp,%rsi), %ymm4
    vmovupd (%r12,%rsi), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm7    /* acc += A[i][j]*x[j]        */
    addq    $32, %rsi
    jmp     .Lp3vec
.Lp3tail:
    cmpq    %r10, %rsi
    jae     .Lp3red
    /* Tail products go into xmm8, NOT into ymm7's low lane: writing an
       xmm register with a VEX.128 instruction zeroes the upper 128
       bits of the matching ymm register, which would destroy the
       vector accumulator's lanes 1..3. */
    vmovsd  (%rbp,%rsi), %xmm4
    vmovsd  (%r12,%rsi), %xmm5
    vfmadd231sd %xmm5, %xmm4, %xmm8
    addq    $8, %rsi
    jmp     .Lp3tail
.Lp3red:
    /* horizontal reduction of the 4-lane accumulator + tail sum     */
    vextractf128 $1, %ymm7, %xmm2
    vaddpd  %xmm2, %xmm7, %xmm7    /* [s0+s2, s1+s3]                 */
    vpermilpd $1, %xmm7, %xmm2     /* [s1+s3, s0+s2]                 */
    vaddsd  %xmm2, %xmm7, %xmm7    /* s0+s2 + s1+s3                  */
    vaddsd  %xmm8, %xmm7, %xmm7    /* ... plus scalar tail products  */
    vmulsd  %xmm0, %xmm7, %xmm7    /* * alpha (xmm0 = alpha)         */
    vaddsd  (%rbx), %xmm7, %xmm7   /* + w[i]                         */
    vmovsd  %xmm7, (%rbx)
    addq    $8, %rbx
    addq    %r10, %rbp
    decq    %rdx
    jnz     .Lp3row

    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemver, .-gemver
