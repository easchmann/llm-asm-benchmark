/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 System V, GNU assembler (AT&T), uses AVX (no AVX-512).
 *
 * A and B are n x n x n arrays, k fastest:
 *      off(i,j,k) = i*IS + j*JS + 8*k,  JS = 8n,  IS = 8n^2
 * Every time step is two identical sweeps of the interior box
 * (1 <= i,j,k <= n-2):  source -> dest with
 *      x = a + 0.125*((a[i+1] - 2a + a[i-1])
 *                   + (a[j+1] - 2a + a[j-1])
 *                   + (a[k+1] - 2a + a[k-1]))
 * so the whole function is 2*tsteps sweeps, alternating A->B and B->A.
 *
 * Register map (constant part):
 *      %rbp = JS = 8n          %rbx = IS = 8n^2
 *      %r14 = m = n-2          %rdi = sweeps left = 2*tsteps
 *      %r12 = source base      %r13 = dest base (swapped per sweep)
 * Loop state:
 *      %r15 = i rows left      %rsi = j rows left      %r11 = chunk/tail count
 *      %rdx = P = source (i,j,k)   %rcx = Q = dest (i,j,k)
 *      %r8  = P+IS (i+1)  %r9  = P-IS (i-1)
 *      %r10 = P+JS (j+1)  %rax = P-JS (j-1)
 *      k+1 / k-1 come from P+8 / P-8
 * YMM: 0=centre 1=k+1 2=k-1 3=j+1 4=j-1 5=i+1 6=i-1 7=2a
 *      8=Di 9=Dj 10=Dk 11=sum 12=result 13=0.125
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        cmpq    $3, %rsi                /* defensive: n >= 3 contract */
        jl      .Ldone
        testq   %rdi, %rdi              /* defensive: tsteps >= 1 */
        jle     .Ldone

        leaq    (,%rsi,8), %rbp         /* JS = 8*n */
        movq    %rbp, %rbx
        imulq   %rsi, %rbx              /* IS = 8*n*n */
        leaq    -2(%rsi), %r14          /* m = n-2 interior points per dim */
        addq    %rdi, %rdi              /* sweeps = 2*tsteps */
        movq    %rdx, %r12              /* source base */
        movq    %rcx, %r13              /* dest base */
        vbroadcastsd .Leighth(%rip), %ymm13

        /* ---------------- one sweep: interior box, source -> dest --------- */
.Lsweep:
        movq    %r14, %r15              /* i rows left */
        leaq    8(%r12,%rbx), %rdx      /* P = S + IS + 8 */
        addq    %rbp, %rdx              /*      + JS  -> (1,1,1) */
        leaq    8(%r13,%rbx), %rcx      /* Q = D + IS + JS + 8 */
        addq    %rbp, %rcx

.Li:
        movq    %r14, %rsi              /* j rows left */

        /* ---------------- one row (fixed i,j, all interior k) -------------- */
.Lj:
        leaq    (%rdx,%rbx), %r8        /* source (i+1,j,k) */
        leaq    (%rdx,%rbp), %r10       /* source (i,j+1,k) */
        movq    %rdx, %r9
        subq    %rbx, %r9               /* source (i-1,j,k) */
        movq    %rdx, %rax
        subq    %rbp, %rax              /* source (i,j-1,k) */

        movq    %r14, %r11
        shrq    $2, %r11                /* number of 4-double chunks */
        jz      .Ltail

        /* ---- main vector path: 4 doubles per iteration (unaligned) -------- */
        .p2align 4
.Lvec:
        vmovupd (%rdx),  %ymm0          /* a          */
        vmovupd 8(%rdx), %ymm1          /* a[k+1]     */
        vmovupd -8(%rdx),%ymm2          /* a[k-1]     */
        vmovupd (%r10),  %ymm3          /* a[j+1]     */
        vmovupd (%rax),  %ymm4          /* a[j-1]     */
        vmovupd (%r8),   %ymm5          /* a[i+1]     */
        vmovupd (%r9),   %ymm6          /* a[i-1]     */

        vaddpd  %ymm0, %ymm0,  %ymm7    /* 2a = a + a */
        vsubpd  %ymm7, %ymm5,  %ymm8    /* a[i+1] - 2a */
        vaddpd  %ymm6, %ymm8,  %ymm8    /* Di = (a[i+1]-2a) + a[i-1] */
        vsubpd  %ymm7, %ymm3,  %ymm9    /* a[j+1] - 2a */
        vaddpd  %ymm4, %ymm9,  %ymm9    /* Dj = (a[j+1]-2a) + a[j-1] */
        vsubpd  %ymm7, %ymm1,  %ymm10   /* a[k+1] - 2a */
        vaddpd  %ymm2, %ymm10, %ymm10   /* Dk = (a[k+1]-2a) + a[k-1] */
        vaddpd  %ymm9, %ymm8,  %ymm11   /* Di + Dj */
        vaddpd  %ymm10,%ymm11, %ymm11   /* (Di+Dj) + Dk */
        vmulpd  %ymm13,%ymm11, %ymm12   /* * 0.125 */
        vaddpd  %ymm12,%ymm0,  %ymm12   /* a + 0.125*D */
        vmovupd %ymm12, (%rcx)          /* store dest */

        addq    $32, %rdx
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r11
        jnz     .Lvec

        /* ---- scalar tail: remaining (n-2) & 3 elements -------------------- */
.Ltail:
        movq    %r14, %r11
        andq    $3, %r11
        jz      .Lrowend
        .p2align 4
.Lsc:
        vmovsd  (%rdx),  %xmm0
        vmovsd  8(%rdx), %xmm1
        vmovsd  -8(%rdx),%xmm2
        vmovsd  (%r10),  %xmm3
        vmovsd  (%rax),  %xmm4
        vmovsd  (%r8),   %xmm5
        vmovsd  (%r9),   %xmm6

        vaddsd  %xmm0, %xmm0,  %xmm7
        vsubsd  %xmm7, %xmm5,  %xmm8
        vaddsd  %xmm6, %xmm8,  %xmm8
        vsubsd  %xmm7, %xmm3,  %xmm9
        vaddsd  %xmm4, %xmm9,  %xmm9
        vsubsd  %xmm7, %xmm1,  %xmm10
        vaddsd  %xmm2, %xmm10, %xmm10
        vaddsd  %xmm9, %xmm8,  %xmm11
        vaddsd  %xmm10,%xmm11, %xmm11
        vmulsd  .Leighth(%rip), %xmm11, %xmm12
        vaddsd  %xmm12,%xmm0,  %xmm12
        vmovsd  %xmm12, (%rcx)

        addq    $8, %rdx
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r11
        jnz     .Lsc

        /* ---- row finished: step from (i,j,n-1) to (i,j+1,1) -------------- */
.Lrowend:
        addq    $16, %rdx
        addq    $16, %rcx
        decq    %rsi
        jnz     .Lj

        /* ---- planes finished: step from (i,n-1,1) to (i+1,1,1) ----------- */
        leaq    (%rdx,%rbp,2), %rdx     /* P += 2*JS */
        leaq    (%rcx,%rbp,2), %rcx     /* Q += 2*JS */
        decq    %r15
        jnz     .Li

        /* ---- sweep finished: swap source / destination roles ------------- */
        xchg    %r12, %r13
        decq    %rdi
        jnz     .Lsweep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 3
.Leighth:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
