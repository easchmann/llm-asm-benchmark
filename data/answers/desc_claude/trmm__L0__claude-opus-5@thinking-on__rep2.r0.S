/* trmm: B := alpha * (L^T-style accumulation as specified) 
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * for (i = 0; i < m; i++)
 *   for (j = 0; j < n; j++) {
 *     for (k = i+1; k < m; k++)
 *       B[i*n+j] += A[k*m+i] * B[k*n+j];
 *     B[i*n+j] *= alpha;
 *   }
 *
 * Row i only reads rows k > i of B, which have not been written yet when
 * i is traversed in increasing order, so the rows can be processed in place.
 * Vectorization is over j only, so the summation order per element is
 * identical to the reference code.
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      /* alpha broadcast                     */

    movq    %rsi, %rbx
    shlq    $3, %rbx                /* rbx = n*8  (B row stride in bytes)   */
    movq    %rdi, %r12
    shlq    $3, %r12                /* r12 = m*8  (A row stride in bytes)   */

    movq    %rcx, %r10              /* r10 = &B[i*n]   (i = 0)              */
    movq    %rdx, %r15
    addq    %r12, %r15              /* r15 = &A[(i+1)*m + i]  (i = 0)       */
    xorq    %r8, %r8                /* i = 0                                */

/* ------------------------------- i loop ------------------------------- */
.Li_loop:
    movq    %rdi, %rbp
    subq    %r8, %rbp
    decq    %rbp                    /* rbp = kcount = m - i - 1             */
    xorq    %r14, %r14              /* r14 = byte offset of j inside row    */

/* ------------------------ 16 columns at a time ------------------------ */
.Lj16_check:
    leaq    128(%r14), %rax
    cmpq    %rbx, %rax
    jg      .Lj8_check

    vmovupd (%r10,%r14), %ymm0
    vmovupd 32(%r10,%r14), %ymm1
    vmovupd 64(%r10,%r14), %ymm2
    vmovupd 96(%r10,%r14), %ymm3

    leaq    (%r10,%rbx), %r11
    addq    %r14, %r11              /* r11 = &B[(i+1)*n + j]                */
    movq    %r15, %r13              /* r13 = &A[(i+1)*m + i]                */
    movq    %rbp, %rax
    testq   %rax, %rax
    jle     .Lj16_store
.Lk16:
    vbroadcastsd (%r13), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%r11), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  96(%r11), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    %rbx, %r11
    addq    %r12, %r13
    decq    %rax
    jnz     .Lk16
.Lj16_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%r10,%r14)
    vmovupd %ymm1, 32(%r10,%r14)
    vmovupd %ymm2, 64(%r10,%r14)
    vmovupd %ymm3, 96(%r10,%r14)
    addq    $128, %r14
    jmp     .Lj16_check

/* ------------------------- 8 columns at a time ------------------------ */
.Lj8_check:
    leaq    64(%r14), %rax
    cmpq    %rbx, %rax
    jg      .Lj4_check

    vmovupd (%r10,%r14), %ymm0
    vmovupd 32(%r10,%r14), %ymm1

    leaq    (%r10,%rbx), %r11
    addq    %r14, %r11
    movq    %r15, %r13
    movq    %rbp, %rax
    testq   %rax, %rax
    jle     .Lj8_store
.Lk8:
    vbroadcastsd (%r13), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    addq    %rbx, %r11
    addq    %r12, %r13
    decq    %rax
    jnz     .Lk8
.Lj8_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%r10,%r14)
    vmovupd %ymm1, 32(%r10,%r14)
    addq    $64, %r14

/* ------------------------- 4 columns at a time ------------------------ */
.Lj4_check:
    leaq    32(%r14), %rax
    cmpq    %rbx, %rax
    jg      .Lj1_check

    vmovupd (%r10,%r14), %ymm0

    leaq    (%r10,%rbx), %r11
    addq    %r14, %r11
    movq    %r15, %r13
    movq    %rbp, %rax
    testq   %rax, %rax
    jle     .Lj4_store
.Lk4:
    vbroadcastsd (%r13), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %rbx, %r11
    addq    %r12, %r13
    decq    %rax
    jnz     .Lk4
.Lj4_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r14)
    addq    $32, %r14

/* ------------------------- scalar remainder --------------------------- */
.Lj1_check:
    cmpq    %rbx, %r14
    jge     .Lj_done
.Lj1:
    vmovsd  (%r10,%r14), %xmm0

    leaq    (%r10,%rbx), %r11
    addq    %r14, %r11
    movq    %r15, %r13
    movq    %rbp, %rax
    testq   %rax, %rax
    jle     .Lj1_store
.Lk1:
    vmovsd  (%r13), %xmm2
    vmulsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %rbx, %r11
    addq    %r12, %r13
    decq    %rax
    jnz     .Lk1
.Lj1_store:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r14)
    addq    $8, %r14
    cmpq    %rbx, %r14
    jl      .Lj1

.Lj_done:
    addq    %rbx, %r10              /* next B row                           */
    addq    %r12, %r15              /* &A[(i+2)*m + (i+1)]                  */
    addq    $8, %r15
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
