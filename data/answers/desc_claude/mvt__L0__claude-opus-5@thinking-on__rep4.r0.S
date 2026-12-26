/* mvt: x1[i] += sum_j A[i*n+j]*y_1[j] ;  x2[i] += sum_j A[j*n+i]*y_2[j]
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Loop 1 is a row-major dot product per row (vectorized over j).
 * Loop 2 is loop-interchanged (j outer, i inner) so that the column
 * accesses of A become contiguous row accesses; the per-element
 * accumulation order of x2 is preserved exactly.  The outer loop is
 * unrolled by 4 rows to cut traffic on x2 by 4x.
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13

    test    %rdi, %rdi
    jle     .Lret

    mov     %rdi, %rbx
    shl     $3, %rbx                /* rbx = n*8 = row size in bytes */

/* ------------------------------------------------------------------ */
/* Loop 1:  for i: x1[i] += sum_j A[i*n+j] * y_1[j]                    */
/* ------------------------------------------------------------------ */
    mov     %r9, %r10               /* r10 = &A[i*n] */
    xor     %r11, %r11              /* r11 = i*8     */

.L1_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %rax, %rax              /* rax = j*8 */

.L1_j8:
    lea     64(%rax), %r13
    cmp     %rbx, %r13
    ja      .L1_j8_end
    vmovupd (%r10,%rax), %ymm2
    vmovupd 32(%r10,%rax), %ymm3
    vmulpd  (%rcx,%rax), %ymm2, %ymm2
    vmulpd  32(%rcx,%rax), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    mov     %r13, %rax
    jmp     .L1_j8
.L1_j8_end:
    vaddpd  %ymm1, %ymm0, %ymm0

    lea     32(%rax), %r13
    cmp     %rbx, %r13
    ja      .L1_j4_end
    vmovupd (%r10,%rax), %ymm2
    vmulpd  (%rcx,%rax), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    mov     %r13, %rax
.L1_j4_end:

    /* horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.L1_j1:
    cmp     %rbx, %rax
    jae     .L1_j1_end
    vmovsd  (%r10,%rax), %xmm2
    vmulsd  (%rcx,%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rax
    jmp     .L1_j1
.L1_j1_end:

    vaddsd  (%rsi,%r11), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11)

    add     %rbx, %r10
    add     $8, %r11
    cmp     %rbx, %r11
    jb      .L1_row

/* ------------------------------------------------------------------ */
/* Loop 2:  for j: for i: x2[i] += A[j*n+i] * y_2[j]                   */
/* (rsi, rcx, rdi, r9 are free to reuse from here on)                  */
/* ------------------------------------------------------------------ */
    mov     %r9, %r10               /* r10 = &A[j*n] */
    xor     %r11, %r11              /* r11 = j*8     */

.L2_j4:
    lea     32(%r11), %r13          /* r13 = (j+4)*8 */
    cmp     %rbx, %r13
    ja      .L2_j4_end

    vbroadcastsd (%r8,%r11), %ymm4
    vbroadcastsd 8(%r8,%r11), %ymm5
    vbroadcastsd 16(%r8,%r11), %ymm6
    vbroadcastsd 24(%r8,%r11), %ymm7

    lea     (%r10,%rbx), %rsi       /* row j+1 */
    lea     (%rsi,%rbx), %rcx       /* row j+2 */
    lea     (%rcx,%rbx), %rdi       /* row j+3 */

    xor     %rax, %rax              /* rax = i*8 */
.L2_i4:
    lea     32(%rax), %r12
    cmp     %rbx, %r12
    ja      .L2_i4_end
    vmovupd (%rdx,%rax), %ymm0
    vmovupd (%r10,%rax), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rsi,%rax), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rcx,%rax), %ymm1
    vmulpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rdi,%rax), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax)
    mov     %r12, %rax
    jmp     .L2_i4
.L2_i4_end:

.L2_i4_tail:
    cmp     %rbx, %rax
    jae     .L2_i4_tail_end
    vmovsd  (%rdx,%rax), %xmm0
    vmovsd  (%r10,%rax), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rcx,%rax), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdi,%rax), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax)
    add     $8, %rax
    jmp     .L2_i4_tail
.L2_i4_tail_end:

    lea     (%rdi,%rbx), %r10       /* advance 4 rows */
    mov     %r13, %r11
    jmp     .L2_j4
.L2_j4_end:

/* remaining 0..3 rows, one at a time */
.L2_j1:
    cmp     %rbx, %r11
    jae     .L2_done
    vbroadcastsd (%r8,%r11), %ymm4
    xor     %rax, %rax
.L2_j1_i4:
    lea     32(%rax), %r12
    cmp     %rbx, %r12
    ja      .L2_j1_i4_end
    vmovupd (%r10,%rax), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  (%rdx,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax)
    mov     %r12, %rax
    jmp     .L2_j1_i4
.L2_j1_i4_end:
.L2_j1_i1:
    cmp     %rbx, %rax
    jae     .L2_j1_i1_end
    vmovsd  (%r10,%rax), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  (%rdx,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax)
    add     $8, %rax
    jmp     .L2_j1_i1
.L2_j1_i1_end:
    add     %rbx, %r10
    add     $8, %r11
    jmp     .L2_j1

.L2_done:
    vzeroupper
.Lret:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
