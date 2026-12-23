/* x86-64 AT&T assembly implementation of:
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Direct (O(n^2)) computation of
 *   y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
 * where w(m) = tw[m] for 0 <= m < n/2, and -tw[m-n/2] for n/2 <= m < n,
 * and w(0) = 1 when n == 1.
 *
 * Complex numbers are stored interleaved (real, imag) as pairs of doubles.
 */

    .text
    .globl fft
    .type fft, @function
fft:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      /* n */
    mov %rsi, %r13      /* tw */
    mov %rdx, %r14      /* x */
    mov %rcx, %r15      /* y */

    cmp $1, %r12
    jne .Lgeneral

    /* n == 1: w(0) = 1, so y[0] = x[0] */
    movupd (%r14), %xmm0
    movupd %xmm0, (%r15)
    jmp .Ldone

.Lgeneral:
    mov %r12, %r8
    dec %r8              /* mask = n - 1 */
    mov %r12, %r9
    shr $1, %r9           /* half = n / 2 */

    xor %r10, %r10        /* k = 0 */
.Louter:
    cmp %r12, %r10
    jge .Louter_done

    pxor %xmm0, %xmm0     /* accumulator = (0,0) */

    xor %r11, %r11        /* j = 0 */
.Linner:
    cmp %r12, %r11
    jge .Linner_done

    mov %r11, %rax
    imul %r10, %rax        /* rax = j*k, truncated to 64 bits */
    and %r8, %rax          /* rax = m = (j*k) mod n  (n is a power of two) */

    xor %ecx, %ecx         /* sign flag = 0 (no negation) */
    cmp %r9, %rax
    jl .Lidx_ok
    sub %r9, %rax          /* idx = m - half */
    mov $1, %ecx           /* sign flag = 1 (negate) */
.Lidx_ok:
    mov %rax, %rdx
    shl $4, %rdx            /* idx * 16 bytes */
    movupd (%r13, %rdx), %xmm1   /* xmm1 = [wr, wi] */

    test %ecx, %ecx
    jz .Lno_negate
    xorpd .Lsignmask_full(%rip), %xmm1
.Lno_negate:

    mov %r11, %rdx
    shl $4, %rdx            /* j * 16 bytes */
    movupd (%r14, %rdx), %xmm2   /* xmm2 = [xr, xi] */

    movapd %xmm2, %xmm3
    unpcklpd %xmm3, %xmm3   /* xmm3 = [xr, xr] */
    movapd %xmm2, %xmm4
    unpckhpd %xmm4, %xmm4   /* xmm4 = [xi, xi] */

    movapd %xmm1, %xmm5
    shufpd $1, %xmm5, %xmm5 /* xmm5 = [wi, wr] */

    mulpd %xmm1, %xmm3      /* xmm3 = [xr*wr, xr*wi] */
    mulpd %xmm5, %xmm4      /* xmm4 = [xi*wi, xi*wr] */

    xorpd .Lsignmask_lo(%rip), %xmm4  /* xmm4 = [-xi*wi, xi*wr] */

    addpd %xmm4, %xmm3      /* xmm3 = [xr*wr - xi*wi, xr*wi + xi*wr] */

    addpd %xmm3, %xmm0      /* accumulate */

    inc %r11
    jmp .Linner

.Linner_done:
    mov %r10, %rdx
    shl $4, %rdx
    movupd %xmm0, (%r15, %rdx)

    inc %r10
    jmp .Louter

.Louter_done:

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

    .size fft, .-fft

    .section .rodata
    .align 16
.Lsignmask_full:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
    .align 16
.Lsignmask_lo:
    .quad 0x8000000000000000
    .quad 0x0000000000000000
