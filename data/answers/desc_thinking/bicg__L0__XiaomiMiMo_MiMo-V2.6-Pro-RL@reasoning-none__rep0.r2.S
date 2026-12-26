/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * System V AMD64 ABI:
 *   rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp) at entry = r.
 *
 * A is n x m row-major: A[i*m + j].
 * s and p have m elements; q and r have n elements.
 * s and q are outputs.
 *
 * Semantics preserved bit-exactly:
 *   - each s[j] update is one mul + one add, per element; it's safe to
 *     vectorise across j because j-slices are independent.
 *   - each q[i] reduction is accumulated strictly left-to-right in j,
 *     one mul + one add per element, matching a non-reassociating
 *     compiled reference.
 */
        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15           /* 48 bytes pushed; r now at 56(%rsp) */

        /* ---------- zero s[0..m-1] ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax
        movq    %rdi, %r11
        shrq    $2, %r11
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %r11
        jnz     .Lzero_vec
.Lzero_tail:
        movq    %rdi, %r11
        andq    $3, %r11
        jz      .Lzero_done
.Lzero_scalar:
        movsd   %xmm0, (%rax)
        addq    $8, %rax
        decq    %r11
        jnz     .Lzero_scalar
.Lzero_done:

        /* ---------- set up row-loop registers ---------- */
        movq    56(%rsp), %r15   /* r base */
        movq    %rdi, %r14       /* m  (preserved across loop) */
        movq    %rcx, %r13       /* s base */
        movq    %r9,  %r12       /* p base */
        movq    %rdx, %rbx       /* A row base */
        movq    %rsi, %rbp       /* rows remaining */

.Lrow:
        vbroadcastsd (%r15), %ymm3    /* r[i] broadcast to 4 lanes */
        movsd   (%r15), %xmm4         /* r[i] scalar */
        vxorpd  %xmm5, %xmm5, %xmm5   /* q[i] accumulator */

        /* ---------- s[j] += r[i] * A[i][j] for j = 0..m-1 ---------- */
        movq    %rbx, %rdx       /* A cursor */
        movq    %r13, %rsi       /* s cursor */
        movq    %r14, %r10
        shrq    $2, %r10         /* full 4-wide chunk count */
        movq    %r14, %r11
        andq    $3, %r11         /* tail count */
        testq   %r10, %r10
        jz      .Ls_tail
.Ls_vec:
        vmovupd (%rdx), %ymm6
        vmovupd (%rsi), %ymm7
        vmulpd  %ymm6, %ymm3, %ymm8    /* r[i] * A */
        vaddpd  %ymm8, %ymm7, %ymm9    /* s + r[i]*A */
        vmovupd %ymm9, (%rsi)
        addq    $32, %rdx
        addq    $32, %rsi
        decq    %r10
        jnz     .Ls_vec
.Ls_tail:
        testq   %r11, %r11
        jz      .Ls_done
.Ls_tail_loop:
        movsd   (%rdx), %xmm6
        movsd   (%rsi), %xmm7
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm7
        movsd   %xmm7, (%rsi)
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %r11
        jnz     .Ls_tail_loop
.Ls_done:

        /* ---------- q[i] += A[i][j] * p[j] for j = 0..m-1 (strict order) ---------- */
        movq    %rbx, %rdx       /* A cursor restart at row base */
        movq    %r12, %r9        /* p cursor */
        movq    %r14, %r11
.Lq_loop:
        movsd   (%rdx), %xmm6
        movsd   (%r9),  %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5
        addq    $8, %rdx
        addq    $8, %r9
        decq    %r11
        jnz     .Lq_loop

        /* store q[i] */
        movsd   %xmm5, (%r8)
        addq    $8, %r8
        addq    $8, %r15

        /* advance A row base by m doubles */
        movq    %r14, %r11
        shlq    $3, %r11
        addq    %r11, %rbx

        decq    %rbp
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   bicg, .-bicg
