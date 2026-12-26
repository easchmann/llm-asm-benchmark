/* --------------------------------------------------------------------
 *  heat3d(long tsteps, long n, double *A, double *B)
 *
 *  x86-64, Linux, System V ABI, GNU assembler (AT&T syntax).
 *  SSE2 / AVX / AVX2 only (no AVX-512), no external calls.
 *
 *  A/B are n*n*n arrays, last index fastest:
 *      (i,j,k) -> A[(i*n + j)*n + k]
 *  Byte strides:  k : 8      j : 8n      i : 8n^2
 *
 *  Per timestep two sweeps are performed:
 *      B = A + 0.125*(D_i A + D_j A + D_k A)
 *      A = B + 0.125*(D_i B + D_j B + D_k B)
 *  Only the interior 1 <= i,j,k <= n-2 is written; boundaries are read only.
 *
 *  Register allocation (all derived at entry, never recomputed):
 *      rbx  = n                      r14 = remaining tsteps
 *      r12  = A (base)               r13 = B (base)
 *      rbp  = (n-2) mod 4            r15 = 16*n   (plane skip)
 *      rsi  = +8n                    rdx = -8n
 *      r8   = +8n^2                  rdi = -8n^2
 *  inside the loops:
 *      rax  = source cursor          rcx  = destination cursor
 *      r9   = vector block / scalar tail counter
 *      r10  = rows left in plane     r11  = planes left
 *      ymm  = scratch (centre, neighbours, accumulators),
 *      ymm15 = 0.125 broadcast (xmm15 used by the scalar tail).
 * --------------------------------------------------------------------
 */

        .text
        .p2align  4
        .globl    heat3d
        .type     heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* tsteps          */
        movq    %rsi, %rbx              /* n               */
        movq    %rdx, %r12              /* A               */
        movq    %rcx, %r13              /* B               */

        /* nothing to do for tsteps <= 0 or n < 3 (no interior) */
        testq   %r14, %r14
        jle     .Ldone
        cmpq    $3, %rbx
        jl      .Ldone

        /* ---- strides ------------------------------------------------ */
        leaq    0(,%rbx,8), %rsi        /* +8n             */
        movq    %rsi, %rdx
        negq    %rdx                    /* -8n             */
        movq    %rsi, %r8
        imulq   %rbx, %r8               /* +8n^2           */
        movq    %r8, %rdi
        negq    %rdi                    /* -8n^2           */
        leaq    (%rsi,%rsi), %r15       /* 16n             */
        leaq    -2(%rbx), %rbp
        andq    $3, %rbp                /* (n-2) mod 4     */

        vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 */

        /* ================= timesteps ================= */
.Ltstep:

        /* ---------- sweep 1 : B <- f(A) ---------- */
        leaq    8(%r8,%rsi), %rax       /* 8n^2 + 8n + 8  */
        addq    %r12, %rax              /* A(1,1,1)       */
        leaq    8(%r8,%rsi), %rcx
        addq    %r13, %rcx              /* B(1,1,1)       */

        movq    %rbx, %r11
        subq    $2, %r11                /* planes = n-2   */
.Lpl1:
        movq    %r11, %r10              /* rows = n-2     */
.Lrow1:
        /* ---- k loop : vector part (4 doubles / iteration) ---- */
        leaq    -2(%rbx), %r9
        shrq    $2, %r9                 /* q = floor((n-2)/4) */
        testq   %r9, %r9
        jz      .Lvt1
.Lvp1:
        vmovupd (%rax), %ymm0           /* S(i,j,k .. k+3)   */
        vmovupd -8(%rax), %ymm1         /* k-1 neighbours    */
        vmovupd 8(%rax), %ymm2          /* k+1 neighbours    */
        vmovupd (%rax,%rdx), %ymm3      /* j-1               */
        vmovupd (%rax,%rsi), %ymm4      /* j+1               */
        vmovupd (%rax,%rdi), %ymm5      /* i-1               */
        vmovupd (%rax,%r8), %ymm6       /* i+1               */
        vaddpd  %ymm0, %ymm0, %ymm8     /* 2*centre (exact)  */

        vsubpd  %ymm8, %ymm6, %ymm7
        vaddpd  %ymm5, %ymm7, %ymm7     /* D_i */
        vsubpd  %ymm8, %ymm4, %ymm9
        vaddpd  %ymm3, %ymm9, %ymm9     /* D_j */
        vsubpd  %ymm8, %ymm2, %ymm10
        vaddpd  %ymm1, %ymm10, %ymm10   /* D_k */
        vaddpd  %ymm9, %ymm7, %ymm7     /* D_i + D_j */
        vaddpd  %ymm10, %ymm7, %ymm7    /* + D_k     */
        vmulpd  %ymm15, %ymm7, %ymm7    /* * 0.125   */
        vaddpd  %ymm0, %ymm7, %ymm7     /* + centre  */
        vmovupd %ymm7, (%rcx)           /* T(i,j,k .. k+3) */

        addq    $32, %rax
        addq    $32, %rcx
        decq    %r9
        jnz     .Lvp1
.Lvt1:
        /* ---- k loop : scalar tail ((n-2) mod 4 elements) ---- */
        movq    %rbp, %r9
        testq   %r9, %r9
        jz      .Lrs1
.Lvs1:
        vmovsd  (%rax), %xmm0
        vmovsd  -8(%rax), %xmm1
        vmovsd  8(%rax), %xmm2
        vmovsd  (%rax,%rdx), %xmm3
        vmovsd  (%rax,%rsi), %xmm4
        vmovsd  (%rax,%rdi), %xmm5
        vmovsd  (%rax,%r8), %xmm6
        vaddsd  %xmm0, %xmm0, %xmm8     /* 2*centre */

        vsubsd  %xmm8, %xmm6, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7     /* D_i */
        vsubsd  %xmm8, %xmm4, %xmm9
        vaddsd  %xmm3, %xmm9, %xmm9     /* D_j */
        vsubsd  %xmm8, %xmm2, %xmm10
        vaddsd  %xmm1, %xmm10, %xmm10   /* D_k */
        vaddsd  %xmm9, %xmm7, %xmm7
        vaddsd  %xmm10, %xmm7, %xmm7
        vmulsd  %xmm15, %xmm7, %xmm7
        vaddsd  %xmm0, %xmm7, %xmm7
        vmovsd  %xmm7, (%rcx)

        addq    $8, %rax
        addq    $8, %rcx
        decq    %r9
        jnz     .Lvs1
.Lrs1:
        /* skip boundary elements (i,j,n-1) and (i,j+1,0) */
        addq    $16, %rax
        addq    $16, %rcx
        decq    %r10
        jnz     .Lrow1

        /* (i,n-1,1) -> (i+1,1,1) : 8n^2 - (n-2)*8n = 16n */
        addq    %r15, %rax
        addq    %r15, %rcx
        decq    %r11
        jnz     .Lpl1

        /* ---------- sweep 2 : A <- f(B) ---------- */
        leaq    8(%r8,%rsi), %rax       /* 8n^2 + 8n + 8  */
        addq    %r13, %rax              /* B(1,1,1)       */
        leaq    8(%r8,%rsi), %rcx
        addq    %r12, %rcx              /* A(1,1,1)       */

        movq    %rbx, %r11
        subq    $2, %r11                /* planes = n-2   */
.Lpl2:
        movq    %r11, %r10              /* rows = n-2     */
.Lrow2:
        /* ---- k loop : vector part (4 doubles / iteration) ---- */
        leaq    -2(%rbx), %r9
        shrq    $2, %r9                 /* q = floor((n-2)/4) */
        testq   %r9, %r9
        jz      .Lvt2
.Lvp2:
        vmovupd (%rax), %ymm0           /* S(i,j,k .. k+3)   */
        vmovupd -8(%rax), %ymm1         /* k-1 neighbours    */
        vmovupd 8(%rax), %ymm2          /* k+1 neighbours    */
        vmovupd (%rax,%rdx), %ymm3      /* j-1               */
        vmovupd (%rax,%rsi), %ymm4      /* j+1               */
        vmovupd (%rax,%rdi), %ymm5      /* i-1               */
        vmovupd (%rax,%r8), %ymm6       /* i+1               */
        vaddpd  %ymm0, %ymm0, %ymm8     /* 2*centre (exact)  */

        vsubpd  %ymm8, %ymm6, %ymm7
        vaddpd  %ymm5, %ymm7, %ymm7     /* D_i */
        vsubpd  %ymm8, %ymm4, %ymm9
        vaddpd  %ymm3, %ymm9, %ymm9     /* D_j */
        vsubpd  %ymm8, %ymm2, %ymm10
        vaddpd  %ymm1, %ymm10, %ymm10   /* D_k */
        vaddpd  %ymm9, %ymm7, %ymm7     /* D_i + D_j */
        vaddpd  %ymm10, %ymm7, %ymm7    /* + D_k     */
        vmulpd  %ymm15, %ymm7, %ymm7    /* * 0.125   */
        vaddpd  %ymm0, %ymm7, %ymm7     /* + centre  */
        vmovupd %ymm7, (%rcx)           /* T(i,j,k .. k+3) */

        addq    $32, %rax
        addq    $32, %rcx
        decq    %r9
        jnz     .Lvp2
.Lvt2:
        /* ---- k loop : scalar tail ((n-2) mod 4 elements) ---- */
        movq    %rbp, %r9
        testq   %r9, %r9
        jz      .Lrs2
.Lvs2:
        vmovsd  (%rax), %xmm0
        vmovsd  -8(%rax), %xmm1
        vmovsd  8(%rax), %xmm2
        vmovsd  (%rax,%rdx), %xmm3
        vmovsd  (%rax,%rsi), %xmm4
        vmovsd  (%rax,%rdi), %xmm5
        vmovsd  (%rax,%r8), %xmm6
        vaddsd  %xmm0, %xmm0, %xmm8     /* 2*centre */

        vsubsd  %xmm8, %xmm6, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7     /* D_i */
        vsubsd  %xmm8, %xmm4, %xmm9
        vaddsd  %xmm3, %xmm9, %xmm9     /* D_j */
        vsubsd  %xmm8, %xmm2, %xmm10
        vaddsd  %xmm1, %xmm10, %xmm10   /* D_k */
        vaddsd  %xmm9, %xmm7, %xmm7
        vaddsd  %xmm10, %xmm7, %xmm7
        vmulsd  %xmm15, %xmm7, %xmm7
        vaddsd  %xmm0, %xmm7, %xmm7
        vmovsd  %xmm7, (%rcx)

        addq    $8, %rax
        addq    $8, %rcx
        decq    %r9
        jnz     .Lvs2
.Lrs2:
        /* skip boundary elements (i,j,n-1) and (i,j+1,0) */
        addq    $16, %rax
        addq    $16, %rcx
        decq    %r10
        jnz     .Lrow2

        /* (i,n-1,1) -> (i+1,1,1) : 8n^2 - (n-2)*8n = 16n */
        addq    %r15, %rax
        addq    %r15, %rcx
        decq    %r11
        jnz     .Lpl2

        decq    %r14
        jnz     .Ltstep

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
        .balign 8
.LC0:
        .quad   0x3fc0000000000000      /* 0.125 */
