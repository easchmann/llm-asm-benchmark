/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   n  -> %rdi
 *   x  -> %rsi
 *   y  -> %rdx
 *   return value in %xmm0
 */
    .text
    .globl  dot
    .type   dot, @function
dot:
    /* four 4-wide accumulators (16 doubles per main iteration) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %eax, %eax              /* i = 0 */

    /* bound for the 16-at-a-time loop: n & -16 */
    mov     %rdi, %r8
    and     $-16, %r8

.Lloop16:
    cmp     %r8, %rax
    jge     .Lloop16_done
    vmovupd   0(%rsi,%rax,8), %ymm4
    vmulpd    0(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    vmovupd  32(%rsi,%rax,8), %ymm5
    vmulpd   32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd   %ymm5, %ymm1, %ymm1
    vmovupd  64(%rsi,%rax,8), %ymm6
    vmulpd   64(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd   %ymm6, %ymm2, %ymm2
    vmovupd  96(%rsi,%rax,8), %ymm7
    vmulpd   96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd   %ymm7, %ymm3, %ymm3
    add     $16, %rax
    jmp     .Lloop16
.Lloop16_done:

    /* bound for the 4-at-a-time loop: n & -4 */
    mov     %rdi, %r9
    and     $-4, %r9

.Lloop4:
    cmp     %r9, %rax
    jge     .Lloop4_done
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Lloop4
.Lloop4_done:

    /* reduce the four accumulators to a single scalar in %xmm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail: remaining 0..3 elements */
.Ltail:
    cmp     %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
