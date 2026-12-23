/*
 * atax(long m, long n, const double *A, const double *x,
 *      double *y, double *tmp)
 *
 *   tmp = A * x           (m elements)
 *   y   = A^T * tmp       (n elements)
 *
 * System V AMD64 ABI:  rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 *
 * Uses only caller-saved registers, never touches the stack, never calls
 * anything.  All loads/stores are unaligned (vmovupd / vmovsd).
 * Vector code uses AVX (256-bit, 4 doubles per vector), no AVX-512.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        /* rax = row stride in bytes = 8*n */
        leaq    (,%rsi,8), %rax

        /* r11 = n & -4 : number of columns handled by the vector loops */
        movq    %rsi, %r11
        andq    $-4, %r11

        /* ---- 1. clear y (its incoming contents are undefined) ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
.Lclear_vec:
        cmpq    %r11, %r10
        jge     .Lclear_tail
        vmovupd %ymm0, (%r8,%r10,8)      /* y[j..j+3] = 0 */
        addq    $4, %r10
        jmp     .Lclear_vec

.Lclear_tail:
        cmpq    %rsi, %r10
        jge     .Lrows
        vmovsd  %xmm0, (%r8,%r10,8)      /* y[j] = 0 */
        addq    $1, %r10
        jmp     .Lclear_tail

        /* ---- 2. main loop over the rows of A ---- */
.Lrows:
        cmpq    $0, %rdi
        jle     .Ldone

        /* 2a. s = dot(A row i, x), four partial sums in ymm1 */
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %r10, %r10
.Ldot_vec:
        cmpq    %r11, %r10
        jge     .Ldot_reduce
        vmovupd (%rdx,%r10,8), %ymm2      /* A[i][j..j+3]        */
        vmulpd  (%rcx,%r10,8), %ymm2, %ymm2 /* *= x[j..j+3]     */
        vaddpd  %ymm2, %ymm1, %ymm1       /* accumulate          */
        addq    $4, %r10
        jmp     .Ldot_vec

.Ldot_reduce:
        /* fold the four lanes into one scalar in xmm0 */
        vextractf128 $1, %ymm1, %xmm2     /* xmm2 = upper 128 bits */
        vaddpd  %xmm2, %xmm1, %xmm1       /* xmm1 = [a0+a2, a1+a3] */
        vhaddpd %xmm1, %xmm1, %xmm0       /* xmm0[0] = total sum   */

        /* scalar tail: the remaining n mod 4 columns */
.Ldot_tail:
        cmpq    %rsi, %r10
        jge     .Ldot_store
        vmovsd  (%rdx,%r10,8), %xmm2      /* A[i][j]           */
        vmulsd  (%rcx,%r10,8), %xmm2, %xmm2 /* *= x[j]         */
        vaddsd  %xmm2, %xmm0, %xmm0       /* s += product      */
        addq    $1, %r10
        jmp     .Ldot_tail

        /* 2b./2c. tmp[i] = s, broadcast s, y[j] += A[i][j]*s */
.Ldot_store:
        vmovsd  %xmm0, (%r9)              /* tmp[i] = s          */
        vbroadcastsd (%r9), %ymm3         /* ymm3 = s,s,s,s      */

        xorq    %r10, %r10
.Lupd_vec:
        cmpq    %r11, %r10
        jge     .Lupd_tail
        vmovupd (%rdx,%r10,8), %ymm4      /* A[i][j..j+3]        */
        vmulpd  %ymm3, %ymm4, %ymm4       /* * s                 */
        vaddpd  (%r8,%r10,8), %ymm4, %ymm4 /* + y[j..j+3]        */
        vmovupd %ymm4, (%r8,%r10,8)       /* y[j..j+3] = ...     */
        addq    $4, %r10
        jmp     .Lupd_vec

.Lupd_tail:
        cmpq    %rsi, %r10
        jge     .Lrow_next
        vmovsd  (%rdx,%r10,8), %xmm4      /* A[i][j]             */
        vmulsd  %xmm3, %xmm4, %xmm4       /* * s                 */
        vaddsd  (%r8,%r10,8), %xmm4, %xmm4 /* + y[j]             */
        vmovsd  %xmm4, (%r8,%r10,8)       /* y[j] = ...          */
        addq    $1, %r10
        jmp     .Lupd_tail

        /* 2d. next row: A += 8*n, tmp += 8, one row fewer to go */
.Lrow_next:
        addq    %rax, %rdx
        addq    $8, %r9
        decq    %rdi
        jmp     .Lrows

.Ldone:
        vzeroupper
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
