/* avg3_sweeps.S
 *
 * void avg3_sweeps(double *w, long reps, double *u, long len)
 *
 * System V AMD64 argument registers:
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * One repetition:
 *   w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0,   1 <= i <= len-2
 *   u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0,   1 <= i <= len-2
 * Elements 0 and len-1 of both arrays are never written.
 *
 * Within each half-sweep all reads come from the other array (which is
 * not modified during that half-sweep and does not overlap the target),
 * so the loop has no loop-carried dependency and is vectorized with
 * 256-bit AVX (4 doubles per iteration).  Only div is used (never a
 * reciprocal multiply), so results are bit-identical to scalar IEEE
 * double arithmetic for the C expression (a+b+c)/3.0.
 */

    .text
    .p2align 4
    .globl avg3_sweeps
    .type  avg3_sweeps, @function
avg3_sweeps:
    vbroadcastsd .LC3(%rip), %ymm7      /* ymm7 = 3.0 in every lane */
    lea -2(%rcx), %r8                   /* r8 = n = len-2 = interior count (>=1) */

    .p2align 4
.Lrep:
    /* ---------------- phase 1: w[i] = avg(u[i-1],u[i],u[i+1]) ---------------- */
    lea 8(%rdx), %rax                   /* rax = &u[i] (i starts at 1) */
    lea 8(%rdi), %r9                    /* r9  = &w[i] */
    mov %r8, %r10
    cmp $4, %r10
    jl .Lw_tail
    .p2align 4
.Lw_vec:
    vmovupd -8(%rax), %ymm0             /* u[i-1 .. i+2] */
    vmovupd   (%rax), %ymm1             /* u[i   .. i+3] */
    vmovupd  8(%rax), %ymm2             /* u[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0          /* (u[i-1]+u[i]) per lane */
    vaddpd %ymm2, %ymm0, %ymm0          /* + u[i+1] */
    vdivpd %ymm7, %ymm0, %ymm0          /* / 3.0 */
    vmovupd %ymm0, (%r9)                /* w[i .. i+3] */
    add $32, %rax
    add $32, %r9
    sub $4, %r10
    cmp $4, %r10
    jge .Lw_vec
.Lw_tail:
    test %r10, %r10
    je .Lw_done
.Lw_scalar:                             /* 0..3 leftover interior elements */
    vmovsd -8(%rax), %xmm0
    vaddsd (%rax), %xmm0, %xmm0
    vaddsd 8(%rax), %xmm0, %xmm0
    vdivsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    add $8, %rax
    add $8, %r9
    dec %r10
    jne .Lw_scalar
.Lw_done:

    /* ---------------- phase 2: u[i] = avg(w[i-1],w[i],w[i+1]) ---------------- */
    lea 8(%rdi), %rax                   /* rax = &w[i] (i starts at 1) */
    lea 8(%rdx), %r9                    /* r9  = &u[i] */
    mov %r8, %r10
    cmp $4, %r10
    jl .Lu_tail
    .p2align 4
.Lu_vec:
    vmovupd -8(%rax), %ymm0             /* w[i-1 .. i+2] */
    vmovupd   (%rax), %ymm1             /* w[i   .. i+3] */
    vmovupd  8(%rax), %ymm2             /* w[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)                /* u[i .. i+3] */
    add $32, %rax
    add $32, %r9
    sub $4, %r10
    cmp $4, %r10
    jge .Lu_vec
.Lu_tail:
    test %r10, %r10
    je .Lu_done
.Lu_scalar:
    vmovsd -8(%rax), %xmm0
    vaddsd (%rax), %xmm0, %xmm0
    vaddsd 8(%rax), %xmm0, %xmm0
    vdivsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    add $8, %rax
    add $8, %r9
    dec %r10
    jne .Lu_scalar
.Lu_done:

    dec %rsi                            /* --reps (>= 1 initially) */
    jne .Lrep

    vzeroupper
    ret
    .size avg3_sweeps, .-avg3_sweeps

    .section .rodata
    .p2align 3
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
