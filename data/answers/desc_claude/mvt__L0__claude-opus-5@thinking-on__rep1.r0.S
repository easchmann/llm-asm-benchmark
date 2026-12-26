/* mvt: x1[i] += sum_j A[i*n+j]*y_1[j] ; x2[i] += sum_j A[j*n+i]*y_2[j]
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Loop 1 is a sequence of row dot products (vectorized over j, 2 accumulators).
 * Loop 2 is restructured as a sequence of AXPY operations over the rows of A
 * (j outer, i inner) so that A is streamed row-major in both phases.  For a
 * fixed i the updates of x2[i] still happen in increasing j order and are kept
 * in a register across a block of 4 rows, so the arithmetic order of loop 2 is
 * identical to the reference code.
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Lret

    mov     %rdi, %r12              /* r12 = n          */
    mov     %r12, %r13
    and     $-8, %r13               /* r13 = n & ~7     */
    mov     %r12, %r14
    and     $-4, %r14               /* r14 = n & ~3     */

/* ------------------------------------------------------------------ */
/* Phase 1:  x1[i] += A[i][0..n-1] . y_1[0..n-1]                      */
/* ------------------------------------------------------------------ */
    mov     %r9,  %r11              /* r11 = &A[i*n]    */
    xor     %r10, %r10              /* i = 0            */

.L1i:
    vmovsd  (%rsi,%r10,8), %xmm0    /* acc0 = { x1[i], 0, 0, 0 } */
    vxorpd  %ymm6, %ymm6, %ymm6     /* acc1 = 0                  */
    xor     %rax, %rax              /* j = 0            */
    test    %r13, %r13
    je      .L1r4

.L1j8:
    vmovupd (%r11,%rax,8),   %ymm1
    vmulpd  (%rcx,%rax,8),   %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%r11,%rax,8), %ymm2
    vmulpd  32(%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    add     $8, %rax
    cmp     %r13, %rax
    jb      .L1j8

.L1r4:
    cmp     %r14, %rax
    jae     .L1hsum
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax

.L1hsum:
    vaddpd  %ymm6, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmp     %r12, %rax
    jae     .L1st
.L1s:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %rax
    cmp     %r12, %rax
    jb      .L1s

.L1st:
    vmovsd  %xmm0, (%rsi,%r10,8)
    lea     (%r11,%r12,8), %r11     /* next row of A    */
    add     $1, %r10
    cmp     %r12, %r10
    jb      .L1i

/* ------------------------------------------------------------------ */
/* Phase 2:  for j: for i:  x2[i] += A[j*n+i] * y_2[j]                */
/* ------------------------------------------------------------------ */
    mov     %r14, %r13              /* r13 = n & ~3     */
    mov     %r12, %rbx
    shl     $3, %rbx                /* rbx = n*8 (row stride in bytes) */
    mov     %r9,  %r11              /* r11 = &A[j*n]    */
    xor     %r10, %r10              /* j = 0            */

/* --- blocks of 4 rows --- */
.L2j4:
    mov     %r12, %rax
    sub     %r10, %rax
    cmp     $4, %rax
    jb      .L2j1

    lea     (%r11,%rbx), %rbp       /* row j+1 */
    lea     (%rbp,%rbx), %r14       /* row j+2 */
    lea     (%r14,%rbx), %r15       /* row j+3 */
    vbroadcastsd (%r8,%r10,8),   %ymm2
    vbroadcastsd 8(%r8,%r10,8),  %ymm3
    vbroadcastsd 16(%r8,%r10,8), %ymm4
    vbroadcastsd 24(%r8,%r10,8), %ymm5

    xor     %rax, %rax
    test    %r13, %r13
    je      .L2t4
.L2i4:
    vmovupd (%rdx,%rax,8), %ymm0
    vmulpd  (%r11,%rax,8), %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%rbp,%rax,8), %ymm3, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%r14,%rax,8), %ymm4, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%r15,%rax,8), %ymm5, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jb      .L2i4

.L2t4:
    cmp     %r12, %rax
    jae     .L2n4
.L2s4:
    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbp,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r14,%rax,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    add     $1, %rax
    cmp     %r12, %rax
    jb      .L2s4

.L2n4:
    lea     (%r15,%rbx), %r11       /* row j+4 */
    add     $4, %r10
    jmp     .L2j4

/* --- remaining single rows --- */
.L2j1:
    cmp     %r12, %r10
    jae     .L2done
.L2j1l:
    vbroadcastsd (%r8,%r10,8), %ymm2
    xor     %rax, %rax
    test    %r13, %r13
    je      .L2t1
.L2i1:
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jb      .L2i1
.L2t1:
    cmp     %r12, %rax
    jae     .L2n1
.L2s1:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    add     $1, %rax
    cmp     %r12, %rax
    jb      .L2s1
.L2n1:
    add     %rbx, %r11
    add     $1, %r10
    cmp     %r12, %r10
    jb      .L2j1l

.L2done:
    vzeroupper

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
