/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Each pass computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 for
 * i in [1, n-2]. The passes alternate between (A -> B) and (B -> A), so
 * 2*tsteps passes are run, with the src/dst roles swapped after each one.
 *
 * Two adjacent outputs are computed per iteration with SSE2 packed ops.
 * divpd/divsd (not multiplication by 1/3) are used so the results match
 * the C expression bit for bit. Each pass reads only src and writes only
 * dst, so processing two elements at a time does not change the result.
 */

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    /* Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
    add     %rdi, %rdi              /* number of passes = 2 * tsteps */
    test    %rdi, %rdi
    jle     .Ldone

    lea     -2(%rsi), %r10          /* r10 = last written index = n-2 */
    mov     %rdx, %r8               /* r8  = src */
    mov     %rcx, %r9               /* r9  = dst */

.Lpass:
    mov     $1, %rax                /* i = 1 */

.Lpair:
    lea     1(%rax), %r11           /* r11 = i+1 */
    cmp     %r10, %r11
    jg      .Ltail                  /* fewer than two elements left */

    movupd  -8(%r8,%rax,8), %xmm0   /* src[i-1], src[i]   */
    movupd  (%r8,%rax,8), %xmm1     /* src[i],   src[i+1] */
    addpd   %xmm1, %xmm0
    movupd  8(%r8,%rax,8), %xmm1    /* src[i+1], src[i+2] */
    addpd   %xmm1, %xmm0
    divpd   .LC3_pair(%rip), %xmm0
    movupd  %xmm0, (%r9,%rax,8)     /* dst[i], dst[i+1] */

    add     $2, %rax
    jmp     .Lpair

.Ltail:
    cmp     %r10, %rax
    jg      .Lpass_done             /* i > n-2: pass finished */

    movsd   -8(%r8,%rax,8), %xmm0
    addsd   (%r8,%rax,8), %xmm0
    addsd   8(%r8,%rax,8), %xmm0
    divsd   .LC3_pair(%rip), %xmm0
    movsd   %xmm0, (%r9,%rax,8)

    inc     %rax
    jmp     .Ltail

.Lpass_done:
    xchg    %r8, %r9                /* swap src and dst for the next pass */
    dec     %rdi
    jnz     .Lpass

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 16
.LC3_pair:
    .double 3.0, 3.0

    .section .note.GNU-stack,"",@progbits
