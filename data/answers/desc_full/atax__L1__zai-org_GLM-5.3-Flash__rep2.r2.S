/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)

   tmp[i] = sum_j A[i][j]*x[j]
   y      = 0 initially; then y[j] += A[i][j]*tmp[i] for all i,j
*/

    .text
    .globl atax
    .p2align 4
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rcx, %rbx          /* rbx = x base pointer                     */
    movq    %r8,  %r12          /* r12 = y base pointer                     */
    /* rdi = m (row countdown), rsi = n,
       rdx = current row cursor within A, r9 = tmp cursor,
       r13 = start of current row                                    */

    /* ---------------- zero y (n doubles) ---------------- */
    movq    %r12, %rax
    vpxor   %xmm1, %xmm1, %xmm1
    movq    %rsi, %r11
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
    vmovsd  %xmm1, (%rax)       /* odd leftover element                     */
.Lzdone:

/* ================================================================== */
/* main loop over rows                                                 */
/* ================================================================== */
.Louter:
    movq    %rdx, %r13          /* r13 = start of current row               */

    /* -------- tmp[i] = dot(A[i], x) -------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0 /* scalar accumulator (tail)               */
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
    jb      .Ldp2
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
    jz      .Ldred
    vmovsd  (%rdx), %xmm3
    vmulsd  (%rcx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jnz     .Ldp1
.Ldred:
    /* reduce ymm1 lanes into the scalar accumulator:                 */
    /* after these three ops xmm4[0] = sum of all 4 lanes of ymm1     */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm1, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    /* reduce ymm2 the same way                                       */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  %xmm0, (%r9)        /* tmp[i] = dot product                     */
    addq    $8,  %r9

    /* ---------------- y[j] += A[i][j] * tmp[i] ---------------------- */
    movq    %r13, %rdx          /* restart A cursor at this row's start     */
    vbroadcastsd %xmm0, %ymm6    /* ymm6 = tmp[i] in all lanes              */
    movq    %r12, %rax          /* rax = y cursor                          */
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
    jb      .Lu2
    vmovupd (%rdx), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vmovupd (%rax), %ymm5
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%rax)
    addq    $32, %rdx
    addq    $32, %rax
    subq    $4, %r11
    jmp     .Lu4
.Lu2:
    cmpq    $2, %r11
    jb      .Lut
    vmovupd (%rdx), %xmm7
    vmulpd  %xmm6, %xmm7, %xmm7
    vmovupd (%rax), %xmm5
    vaddpd  %xmm7, %xmm5, %xmm5
    vmovupd %xmm5, (%rax)
    addq    $16, %rdx
    addq    $16, %rax
    subq    $2, %r11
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

    /* rdx now = row start + 8*n = start of next row                  */
    decq    %rdi
    jnz     .Louter

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
