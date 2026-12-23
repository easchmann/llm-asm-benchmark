/* call-id: 393191
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   for i: x1[i] += sum_j A[i][j]*y_1[j]
 *   for i: x2[i] += sum_j A[j][i]*y_2[j]
 *
 * Both are fused into a single row-major sweep over A:
 *   row i:  acc      = sum_j A[i][j]*y_1[j]   -> x1[i] += acc
 *           x2[j]   += A[i][j]*y_2[i]  for all j
 *
 * Registers:
 *   rdi = n            rsi = x1        rdx = x2
 *   rcx = y_1          r8  = y_2       r9  = &A[i][0]
 *   r10 = i            r11 = byte offset j*8
 *   rbx = n*8 (row stride / tail limit)
 *   rax = (n*8) & -64  (8-wide vector limit, bytes)
 *   r12 = (n*8) & -32  (4-wide vector limit, bytes)
 *
 * SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    test    %rdi, %rdi
    jle     .Lret

    push    %rbx
    push    %r12

    mov     %rdi, %rbx
    shl     $3, %rbx                /* rbx = n*8 */
    mov     %rbx, %rax
    and     $-64, %rax              /* 8-element (64 byte) blocks */
    mov     %rbx, %r12
    and     $-32, %r12              /* 4-element (32 byte) blocks */

    xor     %r10, %r10              /* i = 0 */

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm1    /* ymm1 = y_2[i] broadcast */
    vxorpd  %ymm0, %ymm0, %ymm0         /* acc0 = 0 */
    vxorpd  %ymm5, %ymm5, %ymm5         /* acc1 = 0 */
    xor     %r11, %r11                  /* j byte offset = 0 */

    test    %rax, %rax
    je      .Lv4

    .p2align 4
.Lvec8:
    vmovupd (%r9,%r11), %ymm2
    vmovupd 32(%r9,%r11), %ymm6

    vmulpd  (%rcx,%r11), %ymm2, %ymm3   /* A*y_1 */
    vmulpd  32(%rcx,%r11), %ymm6, %ymm7
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm5, %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2         /* A*y_2[i] */
    vmulpd  %ymm1, %ymm6, %ymm6
    vaddpd  (%rdx,%r11), %ymm2, %ymm2
    vaddpd  32(%rdx,%r11), %ymm6, %ymm6
    vmovupd %ymm2, (%rdx,%r11)
    vmovupd %ymm6, 32(%rdx,%r11)

    add     $64, %r11
    cmp     %rax, %r11
    jb      .Lvec8

.Lv4:
    vaddpd  %ymm5, %ymm0, %ymm0
    cmp     %r12, %r11
    jae     .Lreduce

    vmovupd (%r9,%r11), %ymm2
    vmulpd  (%rcx,%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%r11), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11)
    add     $32, %r11

.Lreduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0         /* scalar sum in xmm0[0] */

    cmp     %rbx, %r11
    jae     .Lstore

    .p2align 4
.Ltail:
    vmovsd  (%r9,%r11), %xmm2
    vmulsd  (%rcx,%r11), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx,%r11), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11)
    add     $8, %r11
    cmp     %rbx, %r11
    jb      .Ltail

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    add     %rbx, %r9               /* next row of A */
    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow

    vzeroupper
    pop     %r12
    pop     %rbx
.Lret:
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
