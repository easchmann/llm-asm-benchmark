/* void atax(long m, long n, const double *A, const double *x,
             const double *x_, double *y, double *tmp)

   atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

   y[j] = sum_i A[i][j] * (sum_k A[i][k]*x[k])
   tmp[i] = sum_j A[i][j] * x[j]
*/

    .text
    .globl atax
    .p2align 4
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rcx, %rbx          /* rbx = x base pointer                    */
    movq    %r8,  %r12          /* r12 = y base pointer                    */
    /* rdi = m (outer countdown), rsi = n,
       rdx = A row pointer (advances by 8*n per row), r9 = tmp pointer   */

    /* ---------------- zero y (n doubles) ---------------- */
    movq    %r12, %rax          /* rax = y cursor                          */
    vpxor   %xmm1, %xmm1, %xmm1 /* xmm1 = 0 (and upper ymm1)               */
    movq    %rsi, %r11          /* count = n                               */
.Lz4:
    cmpq    $4, %r11
    jb      .Lz2
    vmovups %ymm1, (%rax)
    addq    $32, %rax
    subq    $4, %r11
    jmp     .Lz4
.Lz2:
    cmpq    $2, %r11
    jb      .Lz1
    vmovups %xmm1, (%rax)
    addq    $16, %rax
    subq    $2, %r11
.Lz1:
    testq   %r11, %r11
    jz      .Lzdone
    vmovsd  %xmm1, (%rax)       /* zero the odd element (if any)           */
.Lzdone:

/* ================================================================== */
/* main loop over rows                                                 */
/* ================================================================== */
.Louter:
    movq    %rdx, %r13          /* r13 = start of current row              */

    /* -------- tmp[i] = dot(A[i], x) -------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0 /* scalar accumulator                      */
    vxorps  %ymm1, %ymm1, %ymm1 /* vector accumulator 0                    */
    vxorps  %ymm2, %ymm2, %ymm2 /* vector accumulator 1                    */
    movq    %rbx, %rcx          /* rcx = x cursor                          */
    movq    %rsi, %r11          /* r11 = remaining count                   */

.Ldp8:
    cmpq    $8, %r11
    jb      .Ldp4
    vmovupd (%rdx), %ymm3
    vmulpd  (%rcx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd 32(%rdx), %ymm3
    vmulpd  32(%rcx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $64, %rdx
    addq    $64, %rcx
    subq    $8, %r11
    jmp     .Ldp8
.Ldp4:
    cmpq    $4, %r11
    jb      .Ldp1
    vmovupd (%rdx), %ymm3
    vmulpd  (%rcx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %r11
.Ldp2:
    cmpq    $2, %r11
    jb      .Ldp1
    vmovupd (%rdx), %xmm3
    vmulpd  (%rcx), %xmm3, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    addq    $16, %rdx
    addq    $16, %rcx
    subq    $2, %r11
.Ldp1:
    testq   %r11, %r11
    jz      .Ldpre
    vmovsd  (%rdx), %xmm4
    vmulsd  (%rcx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jnz     .Ldp1
.Ldpre:
    /* reduce ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm1, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    /* reduce ymm2 into xmm0 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  %xmm0, (%r9)        /* tmp[i] = dot product                    */
    addq    $8,  %r9

    /* ---------------- y[j] += A[i][j] * tmp[i] ---------------------- */
    movq    %r12, %rax          /* rax = y cursor                          */
    vbroadcastsd %xmm0, %ymm6    /* ymm6 = tmp[i] broadcast                 */
    movq    %rsi, %r11          /* r11 = j count                           */

.Lu8:
    cmpq    $8, %r11
    jb      .Lu4
    vmovupd (%rdx), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vmovupd (%rax), %ymm5
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%rax)
    addq    $64, %rdx
    addq    $64, %rax
    subq    $8, %r11
    jmp     .Lu8
.Lu4:
    cmpq    $4, %r11
    jb      .Lut
    vmovupd (%rdx), %xmm7
    vmulpd  %xmm6, %xmm7, %xmm7
    vmovupd (%rax), %xmm5
    vaddpd  %xmm7, %xmm5, %xmm5
    vmovupd %xmm5, (%rax)
    addq    $32, %rdx
    addq    $32, %rax
    subq    $4, %r11
    jmp     .Lu4
.Lut:
    testq   %r11, %r11
    jz      .Ludone
    vmovsd  (%rdx), %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  (%rax), %xmm7, %xmm7
    vmovsd  %xmm7, (%rax)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %r11
    jnz     .Lut
.Ludone:

    /* by construction rdx has advanced exactly 8*n bytes -> next row */
    decq    %rdi
    jnz     .Louter

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
