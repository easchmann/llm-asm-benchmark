/* heat3d: 3D heat-equation 7-point stencil.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Per time step (Jacobi sweeps):
 *   B(i,j,k) = A + 0.125*( (A(i-1)+A(i+1)-2A) + (A(j-1)+A(j+1)-2A)
 *                          + (A(k-1)+A(k+1)-2A) )
 *            = 0.25*A + 0.125*(sum of the 6 face neighbours)
 *   then the same from B back into A.
 * Boundaries are never written.
 *
 * System V ABI, GNU as, AT&T syntax.  SSE2/AVX/AVX2 only.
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

    vbroadcastsd .Lc0125(%rip), %ymm14   /* 0.125 in all lanes */
    vbroadcastsd .Lc025(%rip), %ymm15    /* 0.25  in all lanes */

    movq    %rdx, %rbx          /* rbx = src (starts as A)      */
    movq    %rcx, %rbp          /* rbp = dst (starts as B)      */
    leaq    (%rdi,%rdi), %r15   /* r15 = number of sweeps = 2*tsteps */
    leaq    -2(%rsi), %r12      /* r12 = w = n-2 = interior width  */
    leaq    0(,%rsi,8), %r10    /* r10 = row stride   = 8*n        */
    movq    %rsi, %r11
    imulq   %rsi, %r11
    shlq    $3, %r11            /* r11 = plane stride = 8*n*n      */
    movq    %r10, %r8
    negq    %r8                 /* r8  = -row stride               */
    movq    %r11, %r9
    negq    %r9                 /* r9  = -plane stride             */
    movq    %r12, %rdi
    shrq    $2, %rdi            /* rdi = full ymm vectors per line */

/* ---------------- one sweep: dst = stencil(src) ---------------- */
.Lsweep:
    movq    $1, %r13            /* i = 1 */
.Li_loop:
    cmpq    %r12, %r13
    jg      .Lsweep_end         /* i > n-2 -> sweep finished */
    movq    %r13, %rax
    imulq   %r11, %rax          /* rax = i*plane (kept for whole j loop) */
    movq    $1, %r14            /* j = 1 */
.Lj_loop:
    cmpq    %r12, %r14
    jg      .Lnext_i
    movq    %r14, %rcx
    imulq   %r10, %rcx
    addq    %rax, %rcx          /* (i*n + j)*8*n bytes */
    leaq    8(%rbx,%rcx), %rsi  /* rsi = &src(i,j,1) */
    leaq    8(%rbp,%rcx), %rdx  /* rdx = &dst(i,j,1) */

    movq    %rdi, %rcx          /* vector trip count */
    testq   %rcx, %rcx
    jz      .Lrem_setup

    .p2align 4
.Lvec_loop:
    vmovupd (%rsi),      %ymm0  /* centre        */
    vmovupd (%rsi,%r9),  %ymm1  /* i-1           */
    vmovupd (%rsi,%r11), %ymm2  /* i+1           */
    vmovupd (%rsi,%r8),  %ymm3  /* j-1           */
    vmovupd (%rsi,%r10), %ymm4  /* j+1           */
    vmovupd -8(%rsi),    %ymm5  /* k-1           */
    vmovupd 8(%rsi),     %ymm6  /* k+1           */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1     /* sum of 6 neighbours  */
    vmulpd  %ymm14, %ymm1, %ymm1    /* * 0.125              */
    vmulpd  %ymm15, %ymm0, %ymm0    /* centre * 0.25        */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Lrem_setup:
    movq    %r12, %rcx
    andq    $3, %rcx            /* leftover elements: w & 3 */
    jz      .Lnext_j
.Lscalar_loop:
    vmovsd  (%rsi),      %xmm0
    vmovsd  (%rsi,%r9),  %xmm1
    vmovsd  (%rsi,%r11), %xmm2
    vmovsd  (%rsi,%r8),  %xmm3
    vmovsd  (%rsi,%r10), %xmm4
    vmovsd  -8(%rsi),    %xmm5
    vmovsd  8(%rsi),     %xmm6
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lnext_j:
    incq    %r14
    jmp     .Lj_loop
.Lnext_i:
    incq    %r13
    jmp     .Li_loop

.Lsweep_end:
    movq    %rbx, %rax          /* swap src/dst roles */
    movq    %rbp, %rbx
    movq    %rax, %rbp
    decq    %r15
    jnz     .Lsweep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .quad   0x3FC0000000000000  /* 0.125 */
.Lc025:
    .quad   0x3FD0000000000000  /* 0.25  */

    .section .note.GNU-stack,"",@progbits
