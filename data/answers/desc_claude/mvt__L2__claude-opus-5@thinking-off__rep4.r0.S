    .text
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)
   rdi = n
   rsi = x1
   rdx = x2
   rcx = y_1
   r8  = y_2
   r9  = A

   For each row i:
     x1[i] += sum_j A[i][j]*y_1[j]
     x2[j] += A[i][j]*y_2[i]
*/

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %rbx          /* n */
    movq    %r9,  %r12          /* row pointer = A + i*n */
    xorq    %r13, %r13          /* i = 0 */

    /* byte length of a row */
    movq    %rbx, %r14
    shlq    $3, %r14            /* n*8 */

.Lrow_loop:
    /* broadcast y_2[i] */
    vbroadcastsd (%r8,%r13,8), %ymm5     /* ymm5 = y2i x4 */

    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %ymm0, %ymm0, %ymm0          /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1          /* acc1 */

    xorq    %rax, %rax                   /* j = 0 */

    /* ---- main loop: 8 doubles per iteration ---- */
    movq    %rbx, %rbp
    andq    $-8, %rbp                    /* j_limit8 = n & ~7 */
    testq   %rbp, %rbp
    je      .Ltail4_setup

.Lloop8:
    vmovupd (%r12,%rax,8),   %ymm2       /* A[i][j..j+3] */
    vmovupd 32(%r12,%rax,8), %ymm3       /* A[i][j+4..j+7] */

    /* dot product accumulation with y_1 */
    vmulpd  (%rcx,%rax,8),   %ymm2, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    /* x2[j..] += A[i][j..] * y_2[i] */
    vmulpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  (%rdx,%rax,8),   %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)

    addq    $8, %rax
    cmpq    %rbp, %rax
    jb      .Lloop8

.Ltail4_setup:
    /* ---- 4-wide step ---- */
    movq    %rbx, %rbp
    andq    $-4, %rbp                    /* n & ~3 */
    cmpq    %rbp, %rax
    jae     .Lreduce

.Lloop4:
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmulpd  %ymm5, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rbp, %rax
    jb      .Lloop4

.Lreduce:
    /* horizontal sum of ymm0 + ymm1 into xmm4 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm4

    /* ---- scalar remainder ---- */
    cmpq    %rbx, %rax
    jae     .Lstore

.Lloop1:
    vmovsd  (%r12,%rax,8), %xmm2         /* a = A[i][j] */
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    vmulsd  %xmm5, %xmm2, %xmm2          /* a * y_2[i] (low lane of ymm5) */
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

    addq    $1, %rax
    cmpq    %rbx, %rax
    jb      .Lloop1

.Lstore:
    /* x1[i] += dot */
    vaddsd  (%rsi,%r13,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r13,8)

    addq    %r14, %r12                   /* row += n*8 */
    addq    $1, %r13
    cmpq    %rbx, %r13
    jb      .Lrow_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
