/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * PolyBench bicg kernel:
 *   s = 0
 *   for i in 0..n-1:            (row loop)
 *       q[i]     = sum_j A[i][j] * p[j]
 *       for j in 0..m-1:
 *           s[j] += r[i] * A[i][j]
 *
 * A is n x m row-major: A[i][j] = A[i*m + j].
 *
 * Registers inside the function:
 *   rbx = m             r12 = A (current row)      rdi = r (current element)
 *   rbp = n (remaining) r13 = s
 *   ymm accums          r14 = q (current element)
 *                       r15 = p
 */
        .text
        .p2align 4
        .globl bicg
        .type  bicg, @function
bicg:
        pushq %rbp
        pushq %rbx
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15

        /* rdi=m rsi=n rdx=A rcx=s r8=q r9=p; 7th arg (r) on the stack */
        movq  %rdi, %rbx                /* rbx = m */
        movq  %rsi, %rbp                /* rbp = n, rows remaining */
        movq  %rdx, %r12                /* r12 = A, current row */
        movq  %rcx, %r13                /* r13 = s */
        movq  %r8,  %r14                /* r14 = q, current element */
        movq  %r9,  %r15                /* r15 = p */
        movq  56(%rsp), %rdi            /* rdi = r, current element */

        /* ---------------- s[j] = 0 for all j ---------------- */
        vxorpd %ymm0, %ymm0, %ymm0
        xorl  %r11d, %r11d              /* byte offset into s */
        movq  %rbx, %rcx
.Lzero_vec:
        cmpq  $4, %rcx
        jb    .Lzero_scalar
        vmovupd %ymm0, (%r13,%r11)      /* s[j..j+3] = 0 */
        addq  $32, %r11
        subq  $4, %rcx
        jmp   .Lzero_vec
.Lzero_scalar:
        testq %rcx, %rcx
        je    .Lzero_done
        vmovsd %xmm0, (%r13,%r11)
        addq  $8, %r11
        subq  $1, %rcx
        jmp   .Lzero_scalar
.Lzero_done:

        testq %rbp, %rbp
        je    .Ldone

        /* ================= main loop over rows i ================= */
.Lrow:
        /* ---- q[i] = sum_j A[i][j] * p[j]  (dot product) ---- */
        vxorpd %xmm1, %xmm1, %xmm1      /* acc0 = 0 (all lanes) */
        vxorpd %xmm2, %xmm2, %xmm2      /* acc1 = 0 */
        vxorpd %xmm6, %xmm6, %xmm6      /* tail partial sum = 0 */
        movq  %r12, %rax                /* rax = &A[i][0] */
        movq  %r15, %r10                /* r10 = &p[0] */
        movq  %rbx, %rcx                /* rcx = j counter (m) */
.Ldot8:
        cmpq  $8, %rcx
        jb    .Ldot4
        vmovupd (%rax), %ymm3
        vmovupd 32(%rax), %ymm4
        vmulpd (%r10), %ymm3, %ymm3     /* A * p */
        vmulpd 32(%r10), %ymm4, %ymm4
        vaddpd %ymm3, %ymm1, %ymm1      /* acc0 += */
        vaddpd %ymm4, %ymm2, %ymm2      /* acc1 += */
        addq  $64, %rax
        addq  $64, %r10
        subq  $8, %rcx
        jmp   .Ldot8
.Ldot4:
        cmpq  $4, %rcx
        jb    .Ldot_scalar
        vmovupd (%rax), %ymm3
        vmulpd (%r10), %ymm3, %ymm3
        vaddpd %ymm3, %ymm1, %ymm1
        addq  $32, %rax
        addq  $32, %r10
        subq  $4, %rcx
        jmp   .Ldot4
.Ldot_scalar:
        testq %rcx, %rcx
        je    .Ldot_reduce
        vmovsd (%rax), %xmm3
        vmulsd (%r10), %xmm3, %xmm3     /* A[j] * p[j] */
        vaddsd %xmm3, %xmm6, %xmm6      /* separate acc: 128-bit ops would
                                           zero the upper lanes of ymm1 */
        addq  $8, %rax
        addq  $8, %r10
        subq  $1, %rcx
        jmp   .Ldot_scalar
.Ldot_reduce:
        vaddpd %ymm2, %ymm1, %ymm1      /* merge the two accumulators */
        vextractf128 $0x1, %ymm1, %xmm2
        vaddpd %xmm2, %xmm1, %xmm1      /* l0=a0+a2, l1=a1+a3 */
        vunpckhpd %xmm1, %xmm1, %xmm2   /* xmm2.l0 = a1+a3 */
        vaddsd %xmm1, %xmm2, %xmm2      /* xmm2.l0 = full vector sum */
        vaddsd %xmm6, %xmm2, %xmm2      /* add scalar tail sum */
        vmovsd %xmm2, (%r14)            /* q[i] = result */
        addq  $8, %r14

        /* ---- s[j] += r[i] * A[i][j] for j = 0..m-1 ---- */
        vbroadcastsd (%rdi), %ymm3      /* ymm3 = r[i] in every lane */
        movq  %r12, %rax                /* rax = &A[i][0] */
        xorl  %r11d, %r11d              /* byte offset into s */
        movq  %rbx, %rcx                /* rcx = j counter (m) */
.Ls8:
        cmpq  $8, %rcx
        jb    .Ls4
        vmulpd (%rax), %ymm3, %ymm5     /* r[i] * A[j..j+3] */
        vmulpd 32(%rax), %ymm3, %ymm6
        vaddpd (%r13,%r11), %ymm5, %ymm5
        vaddpd 32(%r13,%r11), %ymm6, %ymm6
        vmovupd %ymm5, (%r13,%r11)
        vmovupd %ymm6, 32(%r13,%r11)
        addq  $64, %rax
        addq  $64, %r11
        subq  $8, %rcx
        jmp   .Ls8
.Ls4:
        cmpq  $4, %rcx
        jb    .Ls_scalar
        vmulpd (%rax), %ymm3, %ymm5
        vaddpd (%r13,%r11), %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%r11)
        addq  $32, %rax
        addq  $32, %r11
        subq  $4, %rcx
        jmp   .Ls4
.Ls_scalar:
        testq %rcx, %rcx
        je    .Ls_done
        vmovsd (%rax), %xmm5
        vmulsd %xmm3, %xmm5, %xmm5      /* r[i] * A[j] */
        vaddsd (%r13,%r11), %xmm5, %xmm5
        vmovsd %xmm5, (%r13,%r11)
        addq  $8, %rax
        addq  $8, %r11
        subq  $1, %rcx
        jmp   .Ls_scalar
.Ls_done:
        leaq  (%r12,%rbx,8), %r12       /* advance A one row (8*m bytes) */
        addq  $8, %rdi                  /* advance r one element */
        subq  $1, %rbp
        jne   .Lrow

.Ldone:
        popq  %r15
        popq  %r14
        popq  %r13
        popq  %r12
        popq  %rbx
        popq  %rbp
        ret
        .size bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
