/*
 * heat3d(tsteps, n, A, B)   --  x86-64, AT&T syntax, GNU as, Linux / SysV ABI
 *
 * A and B are n x n x n double arrays, element (i,j,k) at base + (i*n+j)*n+k.
 * One "tstep" = two sweeps:  A -> B over the interior,  then B -> A over the
 * interior.  Boundary elements are never written and never read outside the
 * array.  SSE2/AVX/AVX2 only (no AVX-512), no calls are made.
 *
 * Register map (persistent values):
 *   %rbx = s2 = 8*n*n   (plane stride)        %rbp = s1 = 8*n   (row stride)
 *   %rcx = -s1          (index)               %rdx = -s2        (index)
 *   %r12 = cnt = n-2                           %r15 = 2*tsteps (sweep counter)
 *   %r13 = base of the current source array    %r14 = base of the current dest
 *   %ymm15 = 0.125 broadcast
 * Inner loops:
 *   %rdi / %rsi = row base pointers of S / D (start of row, column 0)
 *   %rax = &S[i][j][k] (walking), %r8 = &D[i][j][k] (walking)
 *   %r9 = i counter, %r11 = j counter, %r10 = remaining interior columns
 *
 * Interior point update (done 6 neighbours + centre):
 *      r = c + 0.125 * ( (c[i+1,j,k] - 2c + c[i-1,j,k])
 *                      + (c[i,j+1,k] - 2c + c[i,j-1,k])
 *                      + (c[i,j,k+1] - 2c + c[i,j,k-1]) )
 * Neighbours are addressed with %rbx/%rbp/%rcx/%rdx as index registers, so
 * only the two walking pointers (%rax, %r8) have to be advanced.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp            /* keep %rsp 16-byte aligned */

        testq   %rdi, %rdi          /* tsteps <= 0: nothing to do */
        jle     .Lret
        cmpq    $3, %rsi            /* n < 3: no interior points */
        jl      .Lret

        movq    %rdx, %r13          /* S = A  (source of the first sweep) */
        movq    %rcx, %r14          /* D = B  (destination) */
        leaq    (%rdi,%rdi), %r15   /* 2*tsteps sweeps */
        leaq    -2(%rsi), %r12      /* cnt = n-2 (>= 1) */
        leaq    (,%rsi,8), %rbp     /* s1 = 8*n */
        movq    %rbp, %rbx
        imulq   %rsi, %rbx          /* s2 = 8*n*n */
        movq    %rbp, %rcx
        negq    %rcx                /* -s1 */
        movq    %rbx, %rdx
        negq    %rdx                /* -s2 */
        vbroadcastsd .Lconst0125(%rip), %ymm15

        /* ---------------- one sweep: S -> D over the interior ------------- */
.Lsweep:
        leaq    (%r13,%rbx,1), %rdi /* current source row base */
        addq    %rbp, %rdi          /* S + s2 + s1  -> S[1][1][0] */
        leaq    (%r14,%rbx,1), %rsi /* current destination row base */
        addq    %rbp, %rsi          /* D + s2 + s1  -> D[1][1][0] */
        movq    %r12, %r9           /* i loop: cnt iterations */

.Li:
        movq    %r12, %r11          /* j loop: cnt iterations */

.Lj:
        leaq    8(%rdi), %rax       /* bC = &S[i][j][1] */
        leaq    8(%rsi), %r8        /* bO = &D[i][j][1] */
        movq    %r12, %r10          /* k: cnt interior columns */
        cmpq    $4, %r10
        jb      .Ltail              /* fewer than 4 columns: tail only */

        .p2align 4
.Lavx:
        vmovupd (%rax), %ymm0               /* centre c */
        vmovupd (%rax,%rbx,1), %ymm1        /* c[i+1][j][k] */
        vmovupd (%rax,%rdx,1), %ymm2        /* c[i-1][j][k] */
        vmovupd (%rax,%rbp,1), %ymm3        /* c[i][j+1][k] */
        vmovupd (%rax,%rcx,1), %ymm4        /* c[i][j-1][k] */
        vmovupd 8(%rax), %ymm5              /* c[i][j][k+1] */
        vmovupd -8(%rax), %ymm6             /* c[i][j][k-1] */

        vaddpd  %ymm0, %ymm0, %ymm7         /* 2*c (exact) */
        vsubpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1         /* i-axis second difference */
        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3         /* j-axis second difference */
        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5         /* k-axis second difference */
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1         /* total second difference */
        vmulpd  %ymm15, %ymm1, %ymm1        /* * 0.125 (exact scaling) */
        vaddpd  %ymm1, %ymm0, %ymm0         /* + centre */
        vmovupd %ymm0, (%r8)

        addq    $32, %rax
        addq    $32, %r8
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lavx

        /* ---- tail: 2 columns at a time (SSE 128-bit) ---- */
.Ltail:
        cmpq    $2, %r10
        jb      .Lscalar

        vmovupd (%rax), %xmm0
        vmovupd (%rax,%rbx,1), %xmm1
        vmovupd (%rax,%rdx,1), %xmm2
        vmovupd (%rax,%rbp,1), %xmm3
        vmovupd (%rax,%rcx,1), %xmm4
        vmovupd 8(%rax), %xmm5
        vmovupd -8(%rax), %xmm6

        vaddpd  %xmm0, %xmm0, %xmm7
        vsubpd  %xmm7, %xmm1, %xmm1
        vaddpd  %xmm2, %xmm1, %xmm1
        vsubpd  %xmm7, %xmm3, %xmm3
        vaddpd  %xmm4, %xmm3, %xmm3
        vsubpd  %xmm7, %xmm5, %xmm5
        vaddpd  %xmm6, %xmm5, %xmm5
        vaddpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm5, %xmm1, %xmm1
        vmulpd  %xmm15, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%r8)

        addq    $16, %rax
        addq    $16, %r8
        subq    $2, %r10

        /* ---- tail: one scalar column ---- */
.Lscalar:
        testq   %r10, %r10
        jz      .Lrowdone

        vmovsd  (%rax), %xmm0
        vmovsd  (%rax,%rbx,1), %xmm1
        vmovsd  (%rax,%rdx,1), %xmm2
        vmovsd  (%rax,%rbp,1), %xmm3
        vmovsd  (%rax,%rcx,1), %xmm4
        vmovsd  8(%rax), %xmm5
        vmovsd  -8(%rax), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)

        /* ---- next row of this plane ---- */
.Lrowdone:
        addq    %rbp, %rdi          /* row base += s1 */
        addq    %rbp, %rsi
        decq    %r11
        jnz     .Lj

        /* ---- next plane (row base already advanced cnt times by s1,
               so the remaining distance to the next plane is 2*s1) ---- */
        leaq    (%rdi,%rbp,2), %rdi
        leaq    (%rsi,%rbp,2), %rsi
        decq    %r9
        jnz     .Li

        /* ---- next sweep: roles of A and B exchanged ---- */
        xchgq   %r13, %r14
        decq    %r15
        jnz     .Lsweep

.Lret:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.Lconst0125:
        .quad   0x3fc0000000000000      /* 0.125 */
