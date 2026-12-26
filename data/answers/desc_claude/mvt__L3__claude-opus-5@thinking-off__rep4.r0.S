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
*/

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    /* r10 = row stride in bytes = n*8 */
    mov     %rdi, %r10
    shl     $3, %r10

    /* r11 = number of vector (4-wide) iterations = n & ~3 (as element count) */
    mov     %rdi, %r11
    and     $-4, %r11

    xor     %r12, %r12          /* i = 0 */
    mov     %r9, %r13           /* Arow = A + i*n */

    vzeroupper

.Lrow_loop:
    /* ---- broadcast y_2[i] into ymm15 ---- */
    vbroadcastsd (%r8,%r12,8), %ymm15

    /* accumulators for the dot product A[i,:] . y_1 */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xor     %rbx, %rbx          /* j = 0 */

    /* ================= 8-wide main loop ================= */
    mov     %rdi, %r14
    and     $-8, %r14           /* j limit for 8-wide */
    test    %r14, %r14
    jz      .Lv4_check

.Lv8_loop:
    vmovupd (%r13,%rbx,8), %ymm2        /* A[i, j..j+3]   */
    vmovupd 32(%r13,%rbx,8), %ymm3      /* A[i, j+4..j+7] */

    /* --- dot product part: x1 accumulation --- */
    vmulpd  (%rcx,%rbx,8), %ymm2, %ymm4
    vmulpd  32(%rcx,%rbx,8), %ymm3, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1

    /* --- transpose part: x2[j] += A[i,j]*y_2[i] --- */
    vmulpd  %ymm15, %ymm2, %ymm6
    vmulpd  %ymm15, %ymm3, %ymm7
    vaddpd  (%rdx,%rbx,8), %ymm6, %ymm6
    vaddpd  32(%rdx,%rbx,8), %ymm7, %ymm7
    vmovupd %ymm6, (%rdx,%rbx,8)
    vmovupd %ymm7, 32(%rdx,%rbx,8)

    add     $8, %rbx
    cmp     %r14, %rbx
    jb      .Lv8_loop

.Lv4_check:
    /* ================= 4-wide cleanup ================= */
    cmp     %r11, %rbx
    jae     .Lscalar_check

.Lv4_loop:
    vmovupd (%r13,%rbx,8), %ymm2

    vmulpd  (%rcx,%rbx,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm2, %ymm6
    vaddpd  (%rdx,%rbx,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%rbx,8)

    add     $4, %rbx
    cmp     %r11, %rbx
    jb      .Lv4_loop

.Lscalar_check:
    /* ---- horizontal reduce ymm0 + ymm1 into xmm8 (scalar) ---- */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm8         /* xmm8 = partial dot product */

    /* ================= scalar tail ================= */
    cmp     %rdi, %rbx
    jae     .Lrow_store

.Lscalar_loop:
    vmovsd  (%r13,%rbx,8), %xmm2        /* a = A[i,j] */

    vmovsd  (%rcx,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm8, %xmm8

    vmulsd  %xmm15, %xmm2, %xmm4
    vaddsd  (%rdx,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rbx,8)

    add     $1, %rbx
    cmp     %rdi, %rbx
    jb      .Lscalar_loop

.Lrow_store:
    /* x1[i] += dot */
    vaddsd  (%rsi,%r12,8), %xmm8, %xmm8
    vmovsd  %xmm8, (%rsi,%r12,8)

    add     %r10, %r13          /* Arow += n*8 */
    add     $1, %r12
    cmp     %rdi, %r12
    jb      .Lrow_loop

    vzeroupper

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
