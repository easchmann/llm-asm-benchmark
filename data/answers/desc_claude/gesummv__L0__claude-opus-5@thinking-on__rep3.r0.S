    .text
    .globl gesummv
    .type gesummv, @function

/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * rdi = n        xmm0 = alpha   xmm1 = beta
 * rsi = A        rdx  = B       rcx  = tmp (unused, scratch)
 * r8  = x        r9   = y
 */
gesummv:
    test    %rdi, %rdi
    jle     .Ldone

    push    %rbx
    push    %r12

    mov     %rdi, %r10
    shl     $3, %r10              /* row stride in bytes = n*8     */
    mov     %r10, %rbx
    and     $-64, %rbx            /* limit for 8-double blocks     */
    mov     %r10, %r12
    and     $-32, %r12            /* limit for 4-double blocks     */

    mov     %rdi, %r11            /* rows remaining                */

.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2   /* acc A (part 0)                */
    vxorpd  %xmm3, %xmm3, %xmm3   /* acc A (part 1)                */
    vxorpd  %xmm6, %xmm6, %xmm6   /* acc B (part 0)                */
    vxorpd  %xmm7, %xmm7, %xmm7   /* acc B (part 1)                */
    xor     %rax, %rax            /* byte offset within the row    */

    cmp     %rbx, %rax
    jae     .Lafter8
.Lvec8:
    vmovupd (%r8,%rax), %ymm4
    vmovupd 32(%r8,%rax), %ymm5
    vmulpd  (%rsi,%rax), %ymm4, %ymm8
    vmulpd  32(%rsi,%rax), %ymm5, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    vmulpd  (%rdx,%rax), %ymm4, %ymm10
    vmulpd  32(%rdx,%rax), %ymm5, %ymm11
    vaddpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm11, %ymm7, %ymm7
    add     $64, %rax
    cmp     %rbx, %rax
    jb      .Lvec8

.Lafter8:
    cmp     %r12, %rax
    jae     .Lhsum
    vmovupd (%r8,%rax), %ymm4
    vmulpd  (%rsi,%rax), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%rax), %ymm4, %ymm10
    vaddpd  %ymm10, %ymm6, %ymm6
    add     $32, %rax

.Lhsum:
    /* horizontal reduction of the A accumulators -> xmm2 */
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* horizontal reduction of the B accumulators -> xmm3 */
    vaddpd  %ymm7, %ymm6, %ymm6
    vextractf128 $1, %ymm6, %xmm5
    vaddpd  %xmm5, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm3

.Ltail:
    cmp     %r10, %rax
    jae     .Lfinish
    vmovsd  (%r8,%rax), %xmm4
    vmovsd  (%rsi,%rax), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rdx,%rax), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    add     $8, %rax
    jmp     .Ltail

.Lfinish:
    /* optional: keep tmp[i] consistent with the reference code */
    vmovsd  %xmm2, (%rcx)
    add     $8, %rcx

    vmulsd  %xmm0, %xmm2, %xmm2   /* alpha * tmp[i]                */
    vmulsd  %xmm1, %xmm3, %xmm3   /* beta  * y[i]                  */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    add     $8, %r9

    add     %r10, %rsi
    add     %r10, %rdx
    dec     %r11
    jnz     .Lrow

    vzeroupper
    pop     %r12
    pop     %rbx
.Ldone:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
