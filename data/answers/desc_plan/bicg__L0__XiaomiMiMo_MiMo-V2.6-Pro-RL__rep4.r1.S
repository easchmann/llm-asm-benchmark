        .text
        .p2align 4,,15
        .globl  bicg
        .type   bicg, @function
bicg:
        /* System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp) */
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r10              /* r10 = m                       */
        movq    %r8,  %rdi              /* rdi = running pointer to q[i] */
        movq    %r9,  %r13              /* r13 = base of p               */
        movq    %rcx, %r12              /* r12 = base of s               */
        movq    %rdx, %r14              /* r14 = running pointer into A  */
        movq    40(%rsp), %r15          /* r15 = running pointer to r[i] */

        movq    %r10, %r8
        shrq    $2, %r8                 /* r8  = vec_iters  = m >> 2     */
        andq    $3, %r10
        movq    %r10, %r9               /* r9  = tail_iters = m & 3      */

        /* -------- zero s[0 .. m) ------------------------------------------------ */
        vxorpd  %ymm5, %ymm5, %ymm5     /* +0.0                          */
        movq    %r8, %rcx
        testq   %rcx, %rcx
        je      .Lzero_tail
        movq    %r12, %rdx
.Lzero_vec:
        vmovupd %ymm5, (%rdx)
        addq    $32, %rdx
        decq    %rcx
        jne     .Lzero_vec
.Lzero_tail:
        movq    %r9, %rcx
        testq   %rcx, %rcx
        je      .Lrows
        movq    %r8, %rdx               /* offset = vec_iters * 32       */
        shlq    $5, %rdx
        addq    %r12, %rdx              /* = s + 8*(m & ~3)              */
.Lzero_tail_loop:
        vmovsd  %xmm5, (%rdx)
        addq    $8, %rdx
        decq    %rcx
        jne     .Lzero_tail_loop

        /* -------- loop over the rows i = 0 .. n-1 ------------------------------- */
.Lrows:
        testq   %rsi, %rsi
        je      .Ldone
.Lrow:
        vbroadcastsd (%r15), %ymm0      /* ymm0 = r[i] in all lanes      */
        vxorpd  %xmm5, %xmm5, %xmm5     /* q[i] accumulator = +0.0       */
        movq    %r12, %rdx              /* s  running                    */
        movq    %r13, %rax              /* p  running                    */

        /* -------- inner loop over j, chunks of 4 ------------------------------- */
        movq    %r8, %rcx
        testq   %rcx, %rcx
        je      .Ltail
.Lvec:
        vmovupd (%r14), %ymm1           /* A[i*m + j .. j+3]             */
        vmulpd  %ymm1, %ymm0, %ymm2     /* r[i] * A[...]                 */
        vaddpd  (%rdx), %ymm2, %ymm2    /* + s[j .. j+3]                 */
        vmovupd %ymm2, (%rdx)
        vmovupd (%rax), %ymm3           /* p[j .. j+3]                   */
        vmulpd  %ymm3, %ymm1, %ymm3     /* A[...] * p[...]               */

        /* add the four products to q[i] in increasing j order (bit-exact) */
        vaddsd      %xmm3, %xmm5, %xmm5 /* lane 0  = j+0                 */
        vpermilpd   $1, %xmm3, %xmm6
        vaddsd      %xmm6, %xmm5, %xmm5 /* lane 1  = j+1                 */
        vextractf128 $1, %ymm3, %xmm6
        vaddsd      %xmm6, %xmm5, %xmm5 /* lane 2  = j+2                 */
        vpermilpd   $1, %xmm6, %xmm7
        vaddsd      %xmm7, %xmm5, %xmm5 /* lane 3  = j+3                 */

        addq    $32, %r14
        addq    $32, %rdx
        addq    $32, %rax
        decq    %rcx
        jne     .Lvec

        /* -------- scalar tail: j = (m & ~3) .. m-1 ------------------------------ */
.Ltail:
        movq    %r9, %rcx
        testq   %rcx, %rcx
        je      .Lrow_finish
.Ltail_loop:
        vmovsd  (%r14), %xmm1           /* A[i*m + j]                    */
        vmulsd  %xmm1, %xmm0, %xmm2     /* r[i] * A[...]                 */
        vaddsd  (%rdx), %xmm2, %xmm2    /* + s[j]                        */
        vmovsd  %xmm2, (%rdx)
        vmovsd  (%rax), %xmm3           /* p[j]                          */
        vmulsd  %xmm3, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5     /* q[i] += A[...] * p[j]         */
        addq    $8, %r14
        addq    $8, %rdx
        addq    $8, %rax
        decq    %rcx
        jne     .Ltail_loop

.Lrow_finish:
        vmovsd  %xmm5, (%rdi)           /* q[i]                          */
        addq    $8, %rdi                /* next q[i]                     */
        addq    $8, %r15                /* next r[i]                     */
        decq    %rsi
        jne     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   bicg, .-bicg

        .section        .note.GNU-stack,"",@progbits
