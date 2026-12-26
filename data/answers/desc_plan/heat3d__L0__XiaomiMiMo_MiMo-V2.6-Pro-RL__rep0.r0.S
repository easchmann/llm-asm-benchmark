/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 (System V AMD64 ABI), GNU as (AT&T syntax).
 *
 * One sweep = "interior of dst := 7-point stencil of src".  The C reference
 * performs two sweeps per time step (A->B, then B->A), so the routine is
 * exactly 2*tsteps sweeps with src/dst roles exchanged after each sweep.
 *
 * The contiguous dimension (k) is processed with 256-bit AVX vectors of
 * 4 doubles; the k+/-1 neighbours are the same vectors loaded 8 bytes
 * earlier / later, so no shuffles are needed.  A scalar SSE2 double path
 * handles the (at most 3) elements left at the end of a row.
 *
 * All arithmetic uses the exact evaluation order of the C source
 * (((0.125*sx + 0.125*sy) + 0.125*sz) + c) with no FMA and no
 * re-association, so the results are identical to a strict compilation.
 *
 * Register usage (after initialisation):
 *   rbx = ips = 8*n*n        (i-stride, bytes)      p + rbx  = (i+1,...)
 *   rbp = -ips                                        p + rbp = (i-1,...)
 *   r12 = jps = 8*n          (j-stride, bytes)        p + r12  = (j+1,...)
 *   r13 = -jps                                        p + r13 = (j-1,...)
 *   r14 = inter = n-2        (i/j trip count and number of interior k's)
 *   r15 = 2*tsteps           (number of sweeps remaining)
 *   r9  = base of the source array of the current sweep
 *   r8  = delta = dst base - src base   (dst element = src element + delta)
 *   rcx = p = source address of the current interior element (i,j,k)
 *   rdi = i loop countdown, rax = j loop countdown
 *   rdx = full-vector countdown (inter>>2), rsi = scalar tail countdown (inter&3)
 *   ymm8 = broadcast 0.125 (its low lane is used by the scalar path as well)
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        /* n <= 2: interior empty -> nothing to do */
        cmpq    $3, %rsi
        jl      .Ldone
        /* tsteps <= 0: nothing to do */
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* inter = n - 2  (>= 1 for n >= 3) */
        movq    %rsi, %r14
        subq    $2, %r14

        /* jps = 8*n , -jps */
        leaq    (,%rsi,8), %r12
        movq    %r12, %r13
        negq    %r13

        /* ips = n * jps = 8*n*n , -ips */
        movq    %r12, %rbx
        imulq   %rsi, %rbx
        movq    %rbx, %rbp
        negq    %rbp

        /* src base, delta = B - A */
        movq    %rdx, %r9
        movq    %rcx, %r8
        subq    %rdx, %r8

        /* sweeps = 2 * tsteps */
        leaq    (%rdi,%rdi), %r15

        vbroadcastsd .Leighth(%rip), %ymm8          /* 0.125 */

        .p2align 4
.Lsweep:
        /* p = src + ips + jps + 8  ==  address of (1,1,1) */
        leaq    8(%r9,%rbx), %rcx
        addq    %r12, %rcx
        movq    %r14, %rdi                  /* i countdown = inter */

        .p2align 4
.Li_loop:
        movq    %r14, %rax                  /* j countdown = inter */

        .p2align 4
.Lj_loop:
        movq    %r14, %rdx
        shrq    $2, %rdx                    /* nv = inter >> 2 full vectors */
        movq    %r14, %rsi
        andq    $3, %rsi                    /* tail = inter & 3 scalars */

        testq   %rdx, %rdx
        je      .Lrow_tail

        /* ---- vector loop: k = 1 .. 4*nv , 4 elements per iteration ---- */
        .p2align 4
.Lv_loop:
        vmovupd  (%rcx), %ymm0              /* c = src(i,j,k..k+3) */
        vmovupd  (%rcx,%rbx), %ymm3         /* (i+1,j,k) */
        vmovupd  (%rcx,%rbp), %ymm4         /* (i-1,j,k) */
        vmovupd  (%rcx,%r12), %ymm5         /* (i,j+1,k) */
        vmovupd  (%rcx,%r13), %ymm6         /* (i,j-1,k) */
        vmovupd  8(%rcx), %ymm1             /* (i,j,k+1) */
        vmovupd -8(%rcx), %ymm2             /* (i,j,k-1) */

        vaddpd   %ymm0, %ymm0, %ymm7        /* 2*c (exact) */

        vsubpd   %ymm7, %ymm3, %ymm3
        vaddpd   %ymm4, %ymm3, %ymm3        /* (i+1) - 2c + (i-1) */
        vsubpd   %ymm7, %ymm5, %ymm5
        vaddpd   %ymm6, %ymm5, %ymm5        /* (j+1) - 2c + (j-1) */
        vsubpd   %ymm7, %ymm1, %ymm1
        vaddpd   %ymm2, %ymm1, %ymm1        /* (k+1) - 2c + (k-1) */

        vmulpd   %ymm8, %ymm3, %ymm3        /* * 0.125 */
        vmulpd   %ymm8, %ymm5, %ymm5
        vmulpd   %ymm8, %ymm1, %ymm1

        vaddpd   %ymm5, %ymm3, %ymm3
        vaddpd   %ymm1, %ymm3, %ymm3        /* sx + sy + sz */
        vaddpd   %ymm0, %ymm3, %ymm3        /* + c */

        vmovupd  %ymm3, (%rcx,%r8)          /* dst(i,j,k..k+3) */

        addq     $32, %rcx
        decq     %rdx
        jne      .Lv_loop

        /* ---- scalar tail: the remaining inter&3 elements of the row ---- */
.Lrow_tail:
        testq    %rsi, %rsi
        je       .Lrow_done

        .p2align 4
.Lt_loop:
        vmovsd   (%rcx), %xmm0
        vmovsd   (%rcx,%rbx), %xmm3
        vmovsd   (%rcx,%rbp), %xmm4
        vmovsd   (%rcx,%r12), %xmm5
        vmovsd   (%rcx,%r13), %xmm6
        vmovsd   8(%rcx), %xmm1
        vmovsd  -8(%rcx), %xmm2

        vaddsd   %xmm0, %xmm0, %xmm7

        vsubsd   %xmm7, %xmm3, %xmm3
        vaddsd   %xmm4, %xmm3, %xmm3
        vsubsd   %xmm7, %xmm5, %xmm5
        vaddsd   %xmm6, %xmm5, %xmm5
        vsubsd   %xmm7, %xmm1, %xmm1
        vaddsd   %xmm2, %xmm1, %xmm1

        vmulsd   %xmm8, %xmm3, %xmm3
        vmulsd   %xmm8, %xmm5, %xmm5
        vmulsd   %xmm8, %xmm1, %xmm1

        vaddsd   %xmm5, %xmm3, %xmm3
        vaddsd   %xmm1, %xmm3, %xmm3
        vaddsd   %xmm0, %xmm3, %xmm3

        vmovsd   %xmm3, (%rcx,%r8)

        addq     $8, %rcx
        decq     %rsi
        jne      .Lt_loop

.Lrow_done:
        addq     $16, %rcx                  /* -> (i, j+1, 1) */
        decq     %rax
        jne      .Lj_loop

        leaq     (%rcx,%r12,2), %rcx        /* -> (i+1, 1, 1) */
        decq     %rdi
        jne      .Li_loop

        /* end of sweep: exchange src and dst roles */
        addq     %r8, %r9                   /* new source base = old dest base */
        negq     %r8                        /* delta changes sign */
        decq     %r15
        jne      .Lsweep

        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbp
        popq     %rbx
.Ldone:
        ret
        .size    heat3d, .-heat3d

        .section .rodata
        .align   8
.Leighth:
        .double  0.125
