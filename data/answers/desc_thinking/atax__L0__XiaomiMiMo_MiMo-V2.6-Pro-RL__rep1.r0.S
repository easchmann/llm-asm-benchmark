/*  void atax(long m, long n, const double *A, const double *x,
 *            double *y, double *tmp);
 *
 *  A is m x n row-major, x/y have n elements, tmp has m elements.
 *  System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 *
 *  Register allocation (callee-saved ones are used so that no calls are needed):
 *      rbx  = n
 *      r9   = n & 3        (scalar tail count)
 *      r10  = 8*n          (row stride in bytes)
 *      r11  = n & ~3       (vectorised length)
 *      r12  = x
 *      r13  = y
 *      r14  = &tmp[i]      (advanced by 8 per row)
 *      r15  = &A[i*n]      (advanced by 8*n per row)
 *      rdi  = rows remaining
 *      rax, r8, rcx = scratch (pointers / counters)
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi,   %rbx            /* n                       */
        movq    %rcx,   %r12            /* x                       */
        movq    %r8,    %r13            /* y                       */
        movq    %r9,    %r14            /* tmp                     */
        movq    %rdx,   %r15            /* A                       */

        movq    %rbx,   %r10
        shlq    $3,     %r10            /* row stride = 8*n        */
        movq    %rbx,   %r11
        andq    $-4,    %r11            /* n4 = n & ~3             */
        movq    %rbx,   %r9
        andq    $3,     %r9             /* nt = n & 3              */

        /* ---------------- y[j] = 0.0 ---------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r13,   %rax
        movq    %r11,   %rcx
        shrq    $4,     %rcx            /* n4 / 16                 */
        jz      .Lzero_r4
        .p2align 4
.Lzero16:
        vmovupd %ymm0,   (%rax)
        vmovupd %ymm0, 32(%rax)
        vmovupd %ymm0, 64(%rax)
        vmovupd %ymm0, 96(%rax)
        addq    $128,   %rax
        decq    %rcx
        jnz     .Lzero16
.Lzero_r4:
        movq    %r11,   %rcx
        andq    $15,    %rcx            /* n4 mod 16               */
        jz      .Lzero_t
.Lzero4:
        vmovupd %ymm0,   (%rax)
        addq    $32,    %rax
        subq    $4,     %rcx
        jnz     .Lzero4
.Lzero_t:
        movq    %r9,    %rcx            /* scalar tail             */
        testq   %rcx,   %rcx
        jz      .Lrows
.Lzero_s:
        vmovsd  %xmm0,   (%rax)
        addq    $8,     %rax
        decq    %rcx
        jnz     .Lzero_s

        /* ---------------- main loop over the rows ---------------- */
        .p2align 5
.Lrows:
        /* tmp[i] = sum_j A[i,j] * x[j] */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vpxor   %xmm5, %xmm5, %xmm5
        movq    %r15,   %rax            /* A row                   */
        movq    %r12,   %r8             /* x                       */
        movq    %r11,   %rcx
        shrq    $4,     %rcx
        jz      .Ldot_r4
        .p2align 4
.Ldot16:
        prefetcht0 (%rax,%r10,2)        /* two rows ahead           */
        vmovupd (%rax), %ymm6
        vmulpd  (%r8),  %ymm6, %ymm6
        vaddpd  %ymm6,  %ymm0, %ymm0
        vmovupd 32(%rax), %ymm6
        vmulpd  32(%r8), %ymm6, %ymm6
        vaddpd  %ymm6,  %ymm1, %ymm1
        vmovupd 64(%rax), %ymm6
        vmulpd  64(%r8), %ymm6, %ymm6
        vaddpd  %ymm6,  %ymm2, %ymm2
        vmovupd 96(%rax), %ymm6
        vmulpd  96(%r8), %ymm6, %ymm6
        vaddpd  %ymm6,  %ymm3, %ymm3
        addq    $128,   %rax
        addq    $128,   %r8
        decq    %rcx
        jnz     .Ldot16
.Ldot_r4:
        movq    %r11,   %rcx
        andq    $15,    %rcx
        jz      .Ldot_s
.Ldot4:
        vmovupd (%rax), %ymm6
        vmulpd  (%r8),  %ymm6, %ymm6
        vaddpd  %ymm6,  %ymm4, %ymm4
        addq    $32,    %rax
        addq    $32,    %r8
        subq    $4,     %rcx
        jnz     .Ldot4
.Ldot_s:
        movq    %r9,    %rcx
        testq   %rcx,   %rcx
        jz      .Ldot_red
.Ldot_sloop:
        vmovsd  (%rax), %xmm6
        vmulsd  (%r8),  %xmm6, %xmm6
        vaddsd  %xmm6,  %xmm5, %xmm5
        addq    $8,     %rax
        addq    $8,     %r8
        decq    %rcx
        jnz     .Ldot_sloop
.Ldot_red:
        /* horizontal reduction of ymm0..ymm4 and the scalar tail */
        vaddpd  %ymm1,  %ymm0, %ymm0
        vaddpd  %ymm2,  %ymm0, %ymm0
        vaddpd  %ymm3,  %ymm0, %ymm0
        vaddpd  %ymm4,  %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1,  %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1,  %xmm0, %xmm0
        vaddsd  %xmm5,  %xmm0, %xmm0
        vmovsd  %xmm0,  (%r14)

        /* y[j] += A[i,j] * tmp[i] */
        vbroadcastsd (%r14), %ymm7
        vmovsd  (%r14), %xmm6
        movq    %r15,   %rax
        movq    %r13,   %r8
        movq    %r11,   %rcx
        shrq    $4,     %rcx
        jz      .Lax_r4
        .p2align 4
.Lax16:
        vmulpd  (%rax), %ymm7, %ymm0
        vaddpd  (%r8),  %ymm0, %ymm0
        vmovupd %ymm0,   (%r8)
        vmulpd  32(%rax), %ymm7, %ymm1
        vaddpd  32(%r8), %ymm1, %ymm1
        vmovupd %ymm1, 32(%r8)
        vmulpd  64(%rax), %ymm7, %ymm2
        vaddpd  64(%r8), %ymm2, %ymm2
        vmovupd %ymm2, 64(%r8)
        vmulpd  96(%rax), %ymm7, %ymm3
        vaddpd  96(%r8), %ymm3, %ymm3
        vmovupd %ymm3, 96(%r8)
        addq    $128,   %rax
        addq    $128,   %r8
        decq    %rcx
        jnz     .Lax16
.Lax_r4:
        movq    %r11,   %rcx
        andq    $15,    %rcx
        jz      .Lax_s
.Lax4:
        vmulpd  (%rax), %ymm7, %ymm0
        vaddpd  (%r8),  %ymm0, %ymm0
        vmovupd %ymm0,   (%r8)
        addq    $32,    %rax
        addq    $32,    %r8
        subq    $4,     %rcx
        jnz     .Lax4
.Lax_s:
        movq    %r9,    %rcx
        testq   %rcx,   %rcx
        jz      .Lnext
.Lax_sloop:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm6,  %xmm0, %xmm0
        vaddsd  (%r8),  %xmm0, %xmm0
        vmovsd  %xmm0,   (%r8)
        addq    $8,     %rax
        addq    $8,     %r8
        decq    %rcx
        jnz     .Lax_sloop

.Lnext:
        addq    %r10,   %r15            /* next row of A           */
        addq    $8,     %r14            /* next element of tmp     */
        decq    %rdi                    /* next i                  */
        jnz     .Lrows

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
