/* heat3d: 3-D explicit heat-equation stencil (PolyBench style)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   for t = 1 .. tsteps:
 *       B = A + 0.125*(D_i A + D_j A + D_k A)     (interior only)
 *       A = B + 0.125*(D_i B + D_j B + D_k B)     (interior only)
 *
 * Element (i,j,k) lives at index (i*n + j)*n + k.
 *
 * Register map (steady state):
 *   r8  = src base            r9  = dst base
 *   r10 = +istride (8*n*n)    r14 = -istride
 *   rbx = +jstride (8*n)      rax = -jstride
 *   r12 = m = n-2             r15 = remaining half steps
 *   rbp = src pointer at (i,j,0)   rdi = dst pointer at (i,j,0)
 *   r13 = i counter           rcx = j counter
 *   rsi = src pointer at (i,j,k)   rdx = dst pointer at (i,j,k)
 *   r11 = remaining k elements
 *   ymm14 = 0.125 (bcast)     ymm15 = 2.0 (bcast)
 */

    .text
    .globl heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* half-step count = 2*tsteps (tsteps >= 1) */
    movq    %rdi, %r15
    addq    %r15, %r15

    /* strides */
    movq    %rsi, %rbx
    shlq    $3, %rbx                /* jstride = 8*n        */
    movq    %rsi, %r10
    imulq   %rsi, %r10
    shlq    $3, %r10                /* istride = 8*n*n      */
    movq    %rsi, %r12
    subq    $2, %r12                /* m = n-2  (>= 1)      */
    movq    %rbx, %rax
    negq    %rax                    /* -jstride             */
    movq    %r10, %r14
    negq    %r14                    /* -istride             */

    movq    %rdx, %r8               /* src = A              */
    movq    %rcx, %r9               /* dst = B              */

    vbroadcastsd .LC_half(%rip), %ymm14
    vbroadcastsd .LC_two(%rip),  %ymm15

/* ------------------------------------------------------------------ */
.Lhalf:
    /* pointers to element (1,1,0) of src and dst */
    leaq    (%r8,%r10), %rbp
    addq    %rbx, %rbp
    leaq    (%r9,%r10), %rdi
    addq    %rbx, %rdi
    movq    %r12, %r13              /* i = n-2 iterations   */

.Li:
    movq    %r12, %rcx              /* j = n-2 iterations   */

.Lj:
    leaq    8(%rbp), %rsi           /* &src(i,j,1)          */
    leaq    8(%rdi), %rdx           /* &dst(i,j,1)          */
    movq    %r12, %r11              /* k elements remaining */
    cmpq    $4, %r11
    jb      .Ltail

    .p2align 4
.Lvec:
    vmovupd (%rsi), %ymm0                   /* c            */
    vmovupd -8(%rsi), %ymm1                 /* k-1          */
    vmovupd 8(%rsi), %ymm2                  /* k+1          */
    vmovupd (%rsi,%r14), %ymm3              /* i-1          */
    vmovupd (%rsi,%r10), %ymm4              /* i+1          */
    vmovupd (%rsi,%rax), %ymm5              /* j-1          */
    vmovupd (%rsi,%rbx), %ymm6              /* j+1          */

    vmulpd  %ymm15, %ymm0, %ymm7            /* 2*c          */

    vsubpd  %ymm7, %ymm4, %ymm4             /* ip - 2c      */
    vaddpd  %ymm3, %ymm4, %ymm4             /* + im         */
    vmulpd  %ymm14, %ymm4, %ymm4            /* * 0.125      */

    vsubpd  %ymm7, %ymm6, %ymm6             /* jp - 2c      */
    vaddpd  %ymm5, %ymm6, %ymm6             /* + jm         */
    vmulpd  %ymm14, %ymm6, %ymm6            /* * 0.125      */

    vsubpd  %ymm7, %ymm2, %ymm2             /* kp - 2c      */
    vaddpd  %ymm1, %ymm2, %ymm2             /* + km         */
    vmulpd  %ymm14, %ymm2, %ymm2            /* * 0.125      */

    vaddpd  %ymm6, %ymm4, %ymm4             /* t1 + t2      */
    vaddpd  %ymm2, %ymm4, %ymm4             /* + t3         */
    vaddpd  %ymm0, %ymm4, %ymm4             /* + c          */

    vmovupd %ymm4, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lvec

.Ltail:
    testq   %r11, %r11
    jz      .Lkdone

    .p2align 4
.Ltailloop:
    vmovsd  (%rsi), %xmm0
    vmovsd  -8(%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  (%rsi,%r14), %xmm3
    vmovsd  (%rsi,%r10), %xmm4
    vmovsd  (%rsi,%rax), %xmm5
    vmovsd  (%rsi,%rbx), %xmm6

    vmulsd  %xmm15, %xmm0, %xmm7

    vsubsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4

    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm14, %xmm6, %xmm6

    vsubsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2

    vaddsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4

    vmovsd  %xmm4, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r11
    jnz     .Ltailloop

.Lkdone:
    /* next j */
    addq    %rbx, %rbp
    addq    %rbx, %rdi
    decq    %rcx
    jnz     .Lj

    /* next i: current pointer is rowstart + (n-1)*jstride,
       target is rowstart + (n+1)*jstride  ==>  add 2*jstride */
    leaq    (%rbp,%rbx,2), %rbp
    leaq    (%rdi,%rbx,2), %rdi
    decq    %r13
    jnz     .Li

    /* swap src / dst for the next half step */
    xchgq   %r8, %r9
    decq    %r15
    jnz     .Lhalf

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
    .align  8
.LC_half:
    .double 0.125
.LC_two:
    .double 2.0

    .section .note.GNU-stack,"",@progbits
