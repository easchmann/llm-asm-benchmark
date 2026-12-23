    .text
    .globl cross_accumulate
    .type  cross_accumulate, @function

/* void cross_accumulate(const double *b, double *v, long n,
                         const double *K, double *u, const double *c)
   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c

   u += K * b          (K column-major: K[j*n+i])
   v += K^T * c
*/
cross_accumulate:
    testq   %rdx, %rdx
    jle     .Ldone

    movq    %rdx, %rax          /* rax = n*8 = bytes per column */
    shlq    $3, %rax
    movq    %rdx, %r10          /* r10 = columns remaining */

.Lcol:
    vbroadcastsd (%rdi), %ymm0          /* ymm0 = b[j] broadcast */
    vxorpd  %xmm1, %xmm1, %xmm1         /* dot accumulator 1 */
    vxorpd  %xmm2, %xmm2, %xmm2         /* dot accumulator 2 */
    xorl    %r11d, %r11d                /* byte offset i*8 */

    movq    %rax, %rdx
    andq    $-64, %rdx                  /* limit for 8-wide loop */
    jz      .L4check

.L8:
    vmovupd (%rcx,%r11), %ymm3          /* K col chunk A */
    vmovupd 32(%rcx,%r11), %ymm4        /* K col chunk B */

    vmovupd (%r8,%r11), %ymm5           /* u A */
    vmovupd 32(%r8,%r11), %ymm6         /* u B */
    vmulpd  %ymm0, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmulpd  %ymm0, %ymm4, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm5, (%r8,%r11)
    vmovupd %ymm6, 32(%r8,%r11)

    vmovupd (%r9,%r11), %ymm5           /* c A */
    vmovupd 32(%r9,%r11), %ymm6         /* c B */
    vmulpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $64, %r11
    cmpq    %rdx, %r11
    jb      .L8

.L4check:
    leaq    32(%r11), %rdx
    cmpq    %rax, %rdx
    ja      .Lreduce

    vmovupd (%rcx,%r11), %ymm3
    vmovupd (%r8,%r11), %ymm5
    vmulpd  %ymm0, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r11)
    vmovupd (%r9,%r11), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    movq    %rdx, %r11

.Lreduce:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1         /* xmm1 = partial dot product */

.Lscal:
    cmpq    %rax, %r11
    jae     .Lcolend
    vmovsd  (%rcx,%r11), %xmm3          /* K[j*n+i] */
    vmovsd  (%r8,%r11), %xmm4           /* u[i] */
    vmulsd  %xmm0, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%r11)
    vmovsd  (%r9,%r11), %xmm5           /* c[i] */
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $8, %r11
    jmp     .Lscal

.Lcolend:
    vaddsd  (%rsi), %xmm1, %xmm1        /* v[j] += dot */
    vmovsd  %xmm1, (%rsi)

    addq    $8, %rsi                    /* ++v */
    addq    $8, %rdi                    /* ++b */
    addq    %rax, %rcx                  /* next column of K */
    decq    %r10
    jnz     .Lcol

    vzeroupper
.Ldone:
    ret

    .size cross_accumulate, .-cross_accumulate
    .section .note.GNU-stack,"",@progbits
