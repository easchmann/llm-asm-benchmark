/* jacobi2d(long tsteps, long n, double *A, double *B)
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Executes 2*tsteps passes (src -> dst over interior, then swap roles).
 * Vectorized with AVX2 (4 doubles per chunk), plus a scalar tail.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save args to callee-saved regs. rdi=tsteps, rsi=n, rdx=A, rcx=B */
        movq    %rdx, %r14          /* r14 = A = cur src */
        movq    %rcx, %rbp          /* rbp = B = cur dst */
        movq    %rsi, %r12          /* r12 = n           */
        leaq    (,%rsi,8), %r13     /* r13 = stride = 8*n */
        leaq    (%rdi,%rdi), %r15   /* r15 = 2*tsteps passes */

        /* broadcast constant 0.2 */
        vbroadcastsd .Lc02(%rip), %ymm15
        vmovsd         .Lc02(%rip), %xmm14

        testq   %r15, %r15
        jle     .Lend

/* --- one full pass:  dst[i][j] = 0.2 * (5-point stencil of src) for i,j in [1,n-2] --- */
.Lpass:
        /* Walkers start at column j = 1 of their respective rows for i = 1 */

        /* top = src row (i-1=0), col 1  = src + 8 */
        leaq     8(%r14), %r8

        /* mid = src row (i=1),   col 1  = src + stride + 8 */
        leaq     8(%r14, %r13), %r9

        /* bot = src row (i+1=2), col 1  = src + 2*stride + 8 */
        leaq     8(%r14, %r13, 2), %rsi

        /* dst = dst row (i=1),   col 1  = dst + stride + 8 */
        leaq     8(%rbp, %r13), %rdi

        movq     %r12, %r10
        subq     $2, %r10                /* #rows = n-2 */

.Lrow:
        movq     %r12, %rax
        subq     $2, %rax                /* w = n-2 interior columns */
        movq     %rax, %rbx
        shrq     $2, %rbx                /* #vector chunks of 4 */
        movq     %rax, %r11
        andq     $3, %r11                /* #scalar tail columns */

        movq     %rbx, %rax
        testq    %rax, %rax
        jle      .Ltail

        .p2align 4
.Lvec:
        /* Loads: mid[j-1..j+2], mid[j..j+3], mid[j+1..j+4], top[j..j+3], bot[j..j+3] */
        vmovupd  -8(%r9), %ymm0
        vmovupd   (%r9),  %ymm1
        vmovupd   8(%r9), %ymm2
        vmovupd   (%r8),  %ymm3
        vmovupd   (%rsi), %ymm4

        /* Lane L sum:  mid[j+L-1] + mid[j+L] + mid[j+L+1] + top[j+L] + bot[j+L]
         * Spec order within lane: A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j].
         * FA add is commutative for finite values, so this ordering is bit-identical. */
        vaddpd   %ymm1, %ymm0, %ymm5     /* mid[j-1..] + mid[j..]           */
        vaddpd   %ymm2, %ymm5, %ymm5     /* + mid[j+1..]                    */
        vaddpd   %ymm4, %ymm5, %ymm5     /* + bot (= A[i+1][j])             */
        vaddpd   %ymm3, %ymm5, %ymm5     /* + top (= A[i-1][j])             */
        vmulpd   %ymm15, %ymm5, %ymm5
        vmovupd  %ymm5, (%rdi)

        addq     $32, %r8
        addq     $32, %r9
        addq     $32, %rsi
        addq     $32, %rdi
        decq     %rax
        jnz      .Lvec

.Ltail:
        testq    %r11, %r11
        jle      .Lnxt

        .p2align 4
.Ltail_l:
        vmovsd  -8(%r9), %xmm0
        vmovsd   (%r9),  %xmm1
        vmovsd   8(%r9), %xmm2
        vmovsd   (%r8),  %xmm3
        vmovsd   (%rsi), %xmm4

        vaddsd   %xmm1, %xmm0, %xmm5
        vaddsd   %xmm2, %xmm5, %xmm5
        vaddsd   %xmm4, %xmm5, %xmm5
        vaddsd   %xmm3, %xmm5, %xmm5
        vmulsd   %xmm14, %xmm5, %xmm5
        vmovsd   %xmm5, (%rdi)

        addq     $8, %r8
        addq     $8, %r9
        addq     $8, %rsi
        addq     $8, %rdi
        decq     %r11
        jnz      .Ltail_l

.Lnxt:
        /* Advance to next row's col 1. Per walker we've moved w*8 = (n-2)*8
         * into this row; the row stride is 8n, so the remaining delta is
         * 8n - 8(n-2) = 16 bytes to reach column 1 of the next row. */
        addq     $16, %r8
        addq     $16, %r9
        addq     $16, %rsi
        addq     $16, %rdi
        decq     %r10
        jnz      .Lrow

        /* swap src/dst roles for the next pass */
        xchg     %r14, %rbp
        decq     %r15
        jnz      .Lpass

.Lend:
        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbp
        popq     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lc02:
        .quad   0x3FC999999999999A      /* 0.2 (IEEE-754 double) */
