/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64, Linux, System V ABI, GNU assembler (AT&T syntax).
 * Uses AVX (256-bit loads/computations, 4 doubles) + SSE2 scalar tail.
 * No calls are made; no AVX-512 is used; no FMA is used, so the operation
 * order (and hence the rounding) of the C expression is reproduced exactly:
 *
 *   d = 0.125*((x+ - 2.0*x) + x-)                  [i direction]
 *     + 0.125*((x+ - 2.0*x) + x-)                  [j direction]
 *     + 0.125*((x+ - 2.0*x) + x-)                  [k direction]
 *     + x
 *
 * Register map
 *   %rbx  M  = n-2                     interior extent on each axis
 *   %r12  SJ = n*8                     byte stride of one row   (j)
 *   %r13      = -SJ
 *   %r14  SI = n*n*8                   byte stride of one plane (i)
 *   %r15      = -SI
 *   stack: 0=A , 8=B , 16=tsteps
 *
 *   %r9  source base of current phase
 *   %r10 destination base of current phase
 *   %r11 destination base - source base (added as index for stores)
 *   %r8  pointer to the current source element (i,j,k)
 *   ymm8 = 0.125 broadcast
 *   %rbp i loop counter, %rdi j loop counter,
 *   %rsi vector loop counter, %rcx scalar-tail counter,
 *   %rdx phase counter (2 phases per time step)
 */

        .file   "heat3d.s"
        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        movq    %rdi, 16(%rsp)          /* tsteps          */
        movq    %rdx, 0(%rsp)           /* A               */
        movq    %rcx, 8(%rsp)           /* B               */

        /* ---- strides and iteration counts ---- */
        leaq    -2(%rsi), %rbx          /* rbx = M  = n-2  */
        movq    %rsi, %r12
        shlq    $3, %r12                /* r12 = SJ = n*8      */
        movq    %r12, %r13
        negq    %r13                    /* r13 = -SJ           */
        imulq   %rsi, %rsi              /* rsi = n*n           */
        movq    %rsi, %r14
        shlq    $3, %r14                /* r14 = SI = n*n*8    */
        movq    %r14, %r15
        negq    %r15                    /* r15 = -SI           */

        vbroadcastsd .LC0(%rip), %ymm8  /* ymm8 = 0.125        */

/* ---------- time steps ---------- */
        .p2align 4
.Ltloop:
        movq    16(%rsp), %rdx
        testq   %rdx, %rdx
        jle     .Ldone
        movq    0(%rsp), %r9            /* phase 0: A -> B     */
        movq    8(%rsp), %r10
        movq    $2, %rdx                /* two phases per step */

/* ---------- one sweep: dst <- f(src) ---------- */
        .p2align 4
.Lphase:
        movq    %r10, %r11
        subq    %r9, %r11               /* dest base - src base */
        movq    %r9, %r8
        addq    %r14, %r8               /* + SI   -> (1,1,*)   */
        addq    %r12, %r8               /* + SJ               */
        addq    $8, %r8                 /* + 8  -> &src[1][1][1] */

        movq    %rbx, %rbp              /* i counter = M       */
.Liloop:
        movq    %rbx, %rdi              /* j counter = M       */
.Ljloop:
        movq    %rbx, %rsi
        shrq    $2, %rsi                /* vectors = M/4       */
        movq    %rbx, %rcx
        andq    $3, %rcx                /* scalar tail = M%4   */
        testq   %rsi, %rsi
        je      .Lvdone

        .p2align 4
.Lvloop:
        /* centre  x(i,j,k)                                          */
        vmovupd (%r8), %ymm0
        /* x(i,j,k+1) and x(i,j,k-1)  (shifted loads)                */
        vmovupd 8(%r8), %ymm1
        vmovupd -8(%r8), %ymm2
        /* x(i+1,j,k) , x(i-1,j,k) , x(i,j+1,k) , x(i,j-1,k)         */
        vmovupd (%r8,%r14), %ymm3
        vmovupd (%r8,%r15), %ymm4
        vmovupd (%r8,%r12), %ymm5
        vmovupd (%r8,%r13), %ymm6

        /* 2.0 * x                                                    */
        vaddpd  %ymm0, %ymm0, %ymm7
        /* i direction: 0.125 * ((x+ - 2x) + x-)                      */
        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3
        /* j direction                                                */
        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5
        /* k direction                                                */
        vsubpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1

        vmulpd  %ymm8, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm1, %ymm1

        vaddpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3

        vmovupd %ymm3, (%r8,%r11)
        addq    $32, %r8
        decq    %rsi
        jnz     .Lvloop

        .p2align 4
.Lvdone:
        testq   %rcx, %rcx
        je      .Ltdone

        .p2align 4
.Ltail:                                 /* remaining 0..3 elements     */
        vmovsd  (%r8), %xmm0
        vmovsd  8(%r8), %xmm1
        vmovsd  -8(%r8), %xmm2
        vmovsd  (%r8,%r14), %xmm3
        vmovsd  (%r8,%r15), %xmm4
        vmovsd  (%r8,%r12), %xmm5
        vmovsd  (%r8,%r13), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1

        vmulsd  %xmm8, %xmm3, %xmm3
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  %xmm8, %xmm1, %xmm1

        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3

        vmovsd  %xmm3, (%r8,%r11)
        addq    $8, %r8
        decq    %rcx
        jnz     .Ltail

.Ltdone:
        addq    $16, %r8                /* -> (i, j+1, 1)      */
        decq    %rdi
        jnz     .Ljloop

        leaq    (%r12,%r12), %rax       /* + 2*SJ -> (i+1,1,1) */
        addq    %rax, %r8
        decq    %rbp
        jnz     .Liloop

        /* second phase of the time step: A <-> B                      */
        xchgq   %r9, %r10
        decq    %rdx
        jnz     .Lphase

        decq    16(%rsp)
        jmp     .Ltloop

.Ldone:
        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
