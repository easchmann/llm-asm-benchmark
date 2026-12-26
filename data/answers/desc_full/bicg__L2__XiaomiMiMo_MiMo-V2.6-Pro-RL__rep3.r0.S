/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * Computes   s = A^T * r   and   q = A * p
 * where A is an n x m matrix stored row-major (element (i,j) = A[i*m+j]).
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 * Vector code uses 256-bit AVX (no AVX-512, no FMA, no library calls).
 *
 * Register conventions inside the routine:
 *   r13 = m            (const)      rbx  = s base            (const)
 *   r15 = m >> 2       (const)      r12  = p base            (const)
 *   r14 = m & 3        (const)      r11  = r pointer         (advances)
 *   rsi = rows left                 rdx  = A pointer         (advances)
 *   r8  = q pointer     (advances)  r9   = p walk pointer    (per row)
 *                                   rcx  = s walk pointer    (per row)
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* 7th argument (r) sits on the stack: 8(%rsp) at entry. */
        movq    8(%rsp), %r11

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r13                /* r13 = m                        */
        movq    %rcx, %rbx                /* rbx = s                        */
        movq    %r9,  %r12                /* r12 = p                        */

        movq    %rdi, %r15
        shrq    $2,  %r15                 /* r15 = m >> 2  (4-double blocks)*/
        movq    %rdi, %r14
        andq    $3,  %r14                 /* r14 = m & 3  (scalar leftovers)*/

        /* ------------------------- s[] = 0 ---------------------------- */
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %rbx, %rcx
        movq    %r15, %rax
        testq   %rax, %rax
        jz      .Lzero_tail
.Lzero_blk:
        vmovupd %ymm7, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jnz     .Lzero_blk
.Lzero_tail:
        movq    %r14, %rax
        testq   %rax, %rax
        jz      .Lrows
.Lzero_tail_loop:
        vmovsd  %xmm7, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jnz     .Lzero_tail_loop

        /* ------------------- main loop over rows ---------------------- */
        .p2align 4
.Lrows:
        movq    %r15, %rax                /* blocks left in this row       */
        movq    %rbx, %rcx                /* s walk pointer                */
        movq    %r12, %r9                 /* p walk pointer                */
        vbroadcastsd (%r11), %ymm1        /* ymm1 = r[i] in every lane     */
        vxorpd  %ymm0,  %ymm0,  %ymm0     /* dot accumulators              */
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4
        vxorpd  %xmm11, %xmm11, %xmm11    /* scalar-tail dot accumulator   */

        cmpq    $4, %rax
        jb      .Lsolo

        /* ---- 4 chunks of 4 doubles = 16 columns per iteration -------- */
        .p2align 4
.Lbig:
        vmovupd   0(%rdx), %ymm5
        vmovupd  32(%rdx), %ymm6
        vmovupd  64(%rdx), %ymm7
        vmovupd  96(%rdx), %ymm8

        /* q contribution: acc += A[p] * p[p]                            */
        vmulpd   0(%r9),  %ymm5, %ymm9
        vaddpd   %ymm9, %ymm0, %ymm0
        vmulpd  32(%r9),  %ymm6, %ymm9
        vaddpd   %ymm9, %ymm2, %ymm2
        vmulpd  64(%r9),  %ymm7, %ymm9
        vaddpd   %ymm9, %ymm3, %ymm3
        vmulpd  96(%r9),  %ymm8, %ymm9
        vaddpd   %ymm9, %ymm4, %ymm4

        /* s contribution: s[] += A[] * r[i]                             */
        vmulpd   %ymm1, %ymm5, %ymm10
        vaddpd   0(%rcx), %ymm10, %ymm10
        vmovupd  %ymm10,  0(%rcx)

        vmulpd   %ymm1, %ymm6, %ymm10
        vaddpd  32(%rcx), %ymm10, %ymm10
        vmovupd  %ymm10, 32(%rcx)

        vmulpd   %ymm1, %ymm7, %ymm10
        vaddpd  64(%rcx), %ymm10, %ymm10
        vmovupd  %ymm10, 64(%rcx)

        vmulpd   %ymm1, %ymm8, %ymm10
        vaddpd  96(%rcx), %ymm10, %ymm10
        vmovupd  %ymm10, 96(%rcx)

        addq    $128, %rdx
        addq    $128, %r9
        addq    $128, %rcx
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lbig

        /* ---- remaining 256-bit chunks (0..3 of them) ----------------- */
        .p2align 4
.Lsolo:
        testq   %rax, %rax
        jz      .Lscalar
.Lsolo_loop:
        vmovupd   (%rdx), %ymm5
        vmulpd    (%r9),  %ymm5, %ymm9
        vaddpd    %ymm9,  %ymm0, %ymm0
        vmulpd    %ymm1,  %ymm5, %ymm10
        vaddpd    (%rcx), %ymm10, %ymm10
        vmovupd   %ymm10, (%rcx)
        addq    $32, %rdx
        addq    $32, %r9
        addq    $32, %rcx
        decq    %rax
        jnz     .Lsolo_loop

        /* ---- scalar leftovers (m & 3 columns) ----------------------- */
.Lscalar:
        movq    %r14, %rax
        testq   %rax, %rax
        jz      .Lreduce
.Lscalar_loop:
        vmovsd    (%rdx), %xmm5
        vmulsd    (%r9),  %xmm5, %xmm9
        vaddsd    %xmm9,  %xmm11, %xmm11
        vmulsd    %xmm1,  %xmm5, %xmm10
        vaddsd    (%rcx), %xmm10, %xmm10
        vmovsd    %xmm10, (%rcx)
        addq    $8, %rdx
        addq    $8, %r9
        addq    $8, %rcx
        decq    %rax
        jnz     .Lscalar_loop

        /* ---- horizontal reduction -> q[i] --------------------------- */
.Lreduce:
        vaddpd  %ymm2,  %ymm0, %ymm0
        vaddpd  %ymm3,  %ymm0, %ymm0
        vaddpd  %ymm4,  %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm9
        vaddpd  %xmm9,  %xmm0, %xmm0
        vhaddpd %xmm0,  %xmm0, %xmm0
        vaddsd  %xmm11, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)

        addq    $8, %r8                   /* q[i] stored, advance q        */
        addq    $8, %r11                  /* advance r[i]                  */
        decq    %rsi                      /* next row                      */
        jnz     .Lrows

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
