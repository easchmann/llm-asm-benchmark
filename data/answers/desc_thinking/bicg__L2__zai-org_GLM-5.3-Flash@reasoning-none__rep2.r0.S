/*
 * bicg — s = A^T r,  q = A p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m row-major: A[i*m + j].  s (length m) and q (length n) are
 * outputs, zero-initialized here.  Per row i of A:
 *   q[i]     = dot(row_i, p)                 (dot product, vectorized)
 *   s[0..m-1]+= row_i * r[i]                 (axpy into s, vectorized)
 *
 * Register map (System V ABI):
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 * Callee-saved used: rbx = s base, r12 = p base, r13 = row stride (m*8),
 *   r14 = q out ptr, r15 = r ptr.  r10 = current row of A.
 */
    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  48(%rsp), %r15            /* r (stack argument)                    */
    mov  %r8,  %r14                /* q output pointer                      */
    mov  %rcx, %rbx                /* s base pointer                        */
    mov  %r9,  %r12                /* p base pointer                        */
    mov  %rdx, %r10                /* A base / current row pointer          */

    mov  %rdi, %r13
    shl  $3,   %r13                /* r13 = row stride in bytes (m * 8)     */
    mov  %rdi, %rax
    shr  $2,   %rax
    mov  %rax, %r8                 /* r8 = number of 4-wide vector chunks   */
    mov  %rdi, %rdx
    and  $3,   %rdx                /* rdx = scalar tail element count       */
                                   /* rsi = n (row counter)                 */

    /* ---------------- zero-initialize s (m doubles) ---------------- */
    vxorpd %ymm0, %ymm0, %ymm0
    mov  %rbx, %rcx
    mov  %r8,  %r11
.Lzero_vec:
    test %r11, %r11
    jz   .Lzero_scalar
.Lzero_vec_loop:
    vmovupd %ymm0, (%rcx)
    add  $32, %rcx
    dec  %r11
    jnz  .Lzero_vec_loop
.Lzero_scalar:
    mov  %rdx, %r11
    test %r11, %r11
    jz   .Lzero_done
.Lzero_scalar_loop:
    vmovsd %xmm0, (%rcx)
    add  $8,  %rcx
    dec  %r11
    jnz  .Lzero_scalar_loop
.Lzero_done:

    /* ---------------- guard for n == 0 (defensive) ------------------ */
    test %rsi, %rsi
    jz   .Ldone

    /* ---------------- main loop over rows --------------------------- */
.Lrow:
    vbroadcastsd (%r15), %ymm3     /* ymm3 = r[i] in all lanes              */
    vxorpd %ymm0, %ymm0, %ymm0     /* dot accumulator 0                     */
    vxorpd %ymm1, %ymm1, %ymm1     /* dot accumulator 1                     */
    vxorpd %xmm5, %xmm5, %xmm5     /* scalar tail dot accumulator           */
    mov  %r10, %rax                /* walk current row of A                 */
    mov  %rbx, %rcx                /* walk s                                */
    mov  %r12, %r9                 /* walk p                                */
    mov  %r8,  %r11                /* 4-wide chunk counter                  */

.Lvec2:
    cmp  $2, %r11
    jb   .Lvec1
    /* --- pair of 4-wide chunks (two independent dot accumulators) --- */
    vmovupd (%rax), %ymm4          /* row[j..j+3]                           */
    vmulpd  (%r9),  %ymm4, %ymm2   /* row * p                               */
    vaddpd  %ymm2,  %ymm0, %ymm0   /* dot acc 0                             */
    vmulpd  %ymm3,  %ymm4, %ymm2   /* row * r[i]                            */
    vaddpd  (%rcx), %ymm2, %ymm2   /* s[j..j+3] + row*r[i]                  */
    vmovupd %ymm2,  (%rcx)
    add  $32, %rax
    add  $32, %r9
    add  $32, %rcx
    vmovupd (%rax), %ymm4
    vmulpd  (%r9),  %ymm4, %ymm2
    vaddpd  %ymm2,  %ymm1, %ymm1   /* dot acc 1                             */
    vmulpd  %ymm3,  %ymm4, %ymm2
    vaddpd  (%rcx), %ymm2, %ymm2
    vmovupd %ymm2,  (%rcx)
    add  $32, %rax
    add  $32, %r9
    add  $32, %rcx
    sub  $2,  %r11
    jnz  .Lvec2
.Lvec1:
    test %r11, %r11
    jz   .Ltail
    /* --- single leftover 4-wide chunk --- */
    vmovupd (%rax), %ymm4
    vmulpd  (%r9),  %ymm4, %ymm2
    vaddpd  %ymm2,  %ymm0, %ymm0
    vmulpd  %ymm3,  %ymm4, %ymm2
    vaddpd  (%rcx), %ymm2, %ymm2
    vmovupd %ymm2,  (%rcx)
    add  $32, %rax
    add  $32, %r9
    add  $32, %rcx
.Ltail:
    /* --- scalar tail: m % 4 elements --- */
    test %rdx, %rdx
    jz   .Lq
    mov  %rdx, %r11
.Ltail_loop:
    vmovsd  (%rax), %xmm6          /* row[j]                                */
    vmulsd  (%r9),  %xmm6, %xmm7   /* row[j] * p[j]                         */
    vaddsd  %xmm7,  %xmm5, %xmm5   /* scalar dot accumulator                */
    vmulsd  %xmm3,  %xmm6, %xmm6   /* row[j] * r[i]                         */
    vaddsd  (%rcx), %xmm6, %xmm6   /* s[j] + row[j]*r[i]                    */
    vmovsd  %xmm6,  (%rcx)
    add  $8,  %rax
    add  $8,  %r9
    add  $8,  %rcx
    dec  %r11
    jnz  .Ltail_loop
.Lq:
    /* --- horizontal sum of vector accumulators -> q[i] --- */
    vaddpd       %ymm1, %ymm0, %ymm0   /* merge the two accumulators      */
    vextractf128 $1,    %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0   /* {a0+a2, a1+a3}                  */
    vunpckhpd    %xmm0, %xmm0, %xmm1   /* xmm1 = upper lane               */
    vaddsd       %xmm1, %xmm0, %xmm0   /* full vector sum                 */
    vaddsd       %xmm5,  %xmm0, %xmm0  /* += scalar tail partial sum      */
    vmovsd       %xmm0, (%r14)         /* q[i] = dot                      */
    add  $8,  %r14
    add  %r13, %r10                   /* advance to next row of A        */
    add  $8,  %r15                    /* advance r                       */
    dec  %rsi
    jnz  .Lrow

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
