/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * SSE2 implementation. Each sweep reads only from the source array and
 * writes only to the destination array, so the interior points can be
 * processed in pairs (2 doubles per SSE register) with a scalar tail.
 * Divisions are done with divpd/divsd by 3.0 (not multiplication by
 * 1/3) so results match the reference expression bit for bit.
 *
 * Register use:
 *   rdi = tsteps counter     rsi = n-2 (last interior index)
 *   rdx = A, rcx = B         r8  = src base, r9 = dst base
 *   r10 = phase counter      r11 = i
 *   xmm15 = {3.0, 3.0}
 */

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    test    %rdi, %rdi
    jle     .Ldone

    lea     -2(%rsi), %rsi              /* rsi = n-2 (last interior index) */
    movsd   .Lthree(%rip), %xmm15
    unpcklpd %xmm15, %xmm15             /* xmm15 = {3.0, 3.0} */

.Lstep:
    mov     %rdx, %r8                   /* first phase: src = A */
    mov     %rcx, %r9                   /*              dst = B */
    mov     $2, %r10                    /* two phases per time step */

.Lphase:
    mov     $1, %r11                    /* i = 1 */

    /* Paired loop: handles i and i+1 while i+1 <= n-2 */
.Lpair:
    lea     1(%r11), %rax
    cmp     %rsi, %rax
    jg      .Ltail

    movupd  -8(%r8,%r11,8), %xmm0       /* [src[i-1], src[i]    ] */
    movupd    (%r8,%r11,8), %xmm1       /* [src[i],   src[i+1]  ] */
    movupd   8(%r8,%r11,8), %xmm2       /* [src[i+1], src[i+2]  ] */
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm15, %xmm0
    movupd  %xmm0, (%r9,%r11,8)

    add     $2, %r11
    jmp     .Lpair

    /* Scalar tail: at most one remaining interior element */
.Ltail:
    cmp     %rsi, %r11
    jg      .Lphase_end

    movsd   -8(%r8,%r11,8), %xmm0
    addsd   (%r8,%r11,8), %xmm0
    addsd   8(%r8,%r11,8), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9,%r11,8)

.Lphase_end:
    xchg    %r8, %r9                    /* swap roles for the next phase */
    dec     %r10
    jnz     .Lphase

    dec     %rdi
    jnz     .Lstep

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
