/*  heat3d(tsteps, n, A, B)  — x86-64, System V ABI, GNU as / AT&T, AVX2
 *
 *  Layout:  A[i][j][k] = base[(i*n + j)*n + k]   (k fastest)
 *
 *  Per half-sweep (src -> dst) every interior point (1 <= i,j,k <= n-2)
 *      dst = s + 0.125 * ( (s[i-1] - 2*s[i]) + s[i+1]      // along i
 *                        + (s[j-1] - 2*s[j]) + s[j+1]      // along j
 *                        + (s[k-1] - 2*s[k]) + s[k+1] )    // along k
 *  Only interior elements are stored; boundaries of both arrays are only read.
 *  The whole operation is performed 2*tsteps times (A->B, then B->A, ...).
 */

/* ------------------------------------------------------------------ */
/*  constants                                                          */
        .section .rodata
        .align 8
.LC0:   .double 0.125

        .text
        .globl  heat3d
        .type   heat3d, @function

/* ------------------------------------------------------------------ */
/*  macros                                                             */

/*  one 4-wide (YMM) vector step of the stencil                        */
.macro VCHUNK
        vmovupd  (%r8),  %ymm0           /* centre                    */
        vaddpd   %ymm0,  %ymm0,  %ymm1   /* 2*centre                  */
        vmovupd  -8(%r8), %ymm2          /* k-1                       */
        vsubpd   %ymm1,  %ymm2,  %ymm2
        vmovupd  8(%r8),  %ymm3          /* k+1                       */
        vaddpd   %ymm3,  %ymm2,  %ymm2   /* dZ                        */
        vmovupd  (%r9),  %ymm3           /* j-1                       */
        vsubpd   %ymm1,  %ymm3,  %ymm3
        vmovupd  (%r10), %ymm4           /* j+1                       */
        vaddpd   %ymm4,  %ymm3,  %ymm3   /* dY                        */
        vmovupd  (%r11), %ymm4           /* i-1                       */
        vsubpd   %ymm1,  %ymm4,  %ymm4
        vmovupd  (%rdx), %ymm5           /* i+1                       */
        vaddpd   %ymm5,  %ymm4,  %ymm4   /* dX                        */
        vaddpd   %ymm3,  %ymm2,  %ymm2
        vaddpd   %ymm4,  %ymm2,  %ymm2   /* dX + dY + dZ              */
        vmulpd   %ymm15, %ymm2, %ymm2    /* * 0.125                   */
        vaddpd   %ymm2,  %ymm0,  %ymm0
        vmovupd  %ymm0,  (%rcx)
.endm

/*  one 2-wide (XMM) vector step                                       */
.macro XCHUNK
        vmovupd  (%r8),  %xmm0
        vaddpd   %xmm0,  %xmm0,  %xmm1
        vmovupd  -8(%r8), %xmm2
        vsubpd   %xmm1,  %xmm2,  %xmm2
        vmovupd  8(%r8),  %xmm3
        vaddpd   %xmm3,  %xmm2,  %xmm2
        vmovupd  (%r9),  %xmm3
        vsubpd   %xmm1,  %xmm3,  %xmm3
        vmovupd  (%r10), %xmm4
        vaddpd   %xmm4,  %xmm3,  %xmm3
        vmovupd  (%r11), %xmm4
        vsubpd   %xmm1,  %xmm4,  %xmm4
        vmovupd  (%rdx), %xmm5
        vaddpd   %xmm5,  %xmm4,  %xmm4
        vaddpd   %xmm3,  %xmm2,  %xmm2
        vaddpd   %xmm4,  %xmm2,  %xmm2
        vmulpd   %xmm15, %xmm2, %xmm2    /* low 2 lanes = 0.125 */
        vaddpd   %xmm2,  %xmm0,  %xmm0
        vmovupd  %xmm0,  (%rcx)
.endm

/*  one scalar step                                                    */
.macro SCHUNK
        vmovsd   (%r8),  %xmm0
        vaddsd   %xmm0,  %xmm0,  %xmm1
        vmovsd   -8(%r8), %xmm2
        vsubsd   %xmm1,  %xmm2,  %xmm2
        vmovsd   8(%r8),  %xmm3
        vaddsd   %xmm3,  %xmm2,  %xmm2
        vmovsd   (%r9),  %xmm3
        vsubsd   %xmm1,  %xmm3,  %xmm3
        vmovsd   (%r10), %xmm4
        vaddsd   %xmm4,  %xmm3,  %xmm3
        vmovsd   (%r11), %xmm4
        vsubsd   %xmm1,  %xmm4,  %xmm4
        vmovsd   (%rdx), %xmm5
        vaddsd   %xmm5,  %xmm4,  %xmm4
        vaddsd   %xmm3,  %xmm2,  %xmm2
        vaddsd   %xmm4,  %xmm2,  %xmm2
        vmulsd   %xmm15, %xmm2, %xmm2
        vaddsd   %xmm2,  %xmm0,  %xmm0
        vmovsd   %xmm0,  (%rcx)
.endm

.macro ADV32
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rdx
        addq    $32, %rcx
.endm

.macro ADV16
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        addq    $16, %rdx
        addq    $16, %rcx
.endm

.macro ADV8
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rdx
        addq    $8, %rcx
.endm

/* ------------------------------------------------------------------ */
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* nothing to do for tsteps <= 0 or n < 3 (empty interior) */
        cmpq    $1, %rdi
        jl      .Ldone
        cmpq    $3, %rsi
        jl      .Ldone

        leaq    -2(%rsi), %rbp          /* lim = n-2  (trip count)     */
        leaq    (,%rsi,8), %r12         /* S_j = 8*n                   */
        movq    %r12, %r15
        imulq   %rsi, %r15              /* S_i = 8*n*n                 */

        leaq    8(%rdx,%r12), %r13      /* &A[1][1][1]                 */
        addq    %r15, %r13
        leaq    8(%rcx,%r12), %r14      /* &B[1][1][1]                 */
        addq    %r15, %r14

        addq    %rdi, %rdi              /* sweeps = 2*tsteps           */
        vbroadcastsd .LC0(%rip), %ymm15

        /* ---------------------------------------------------- sweeps */
.Lsweep:
        movq    %r13, %r8               /* pC  source centre  (i,j,1)  */
        movq    %r8,   %r9
        subq    %r12,  %r9              /* pJ-  (i,j-1,1)              */
        movq    %r8,   %r10
        addq    %r12,  %r10             /* pJ+  (i,j+1,1)              */
        movq    %r8,   %r11
        subq    %r15,  %r11             /* pI-  (i-1,j,1)              */
        movq    %r8,   %rdx
        addq    %r15,  %rdx             /* pI+  (i+1,j,1)              */
        movq    %r14,  %rcx             /* pO  destination (i,j,1)     */

        movq    %rbp,  %rbx             /* i = 1 .. n-2                */
.Lloop_i:
        movq    %rbp,  %rax             /* j = 1 .. n-2                */
.Lloop_j:
        movq    %rbp,  %rsi             /* k = 1 .. n-2                */

        /* --- vectorised core: 8 elements per iteration ------------ */
        cmpq    $8, %rsi
        jb      .Lk_lt8
.Lloop_k8:
        VCHUNK
        ADV32
        VCHUNK
        ADV32
        subq    $8, %rsi
        cmpq    $8, %rsi
        jae     .Lloop_k8

        /* --- one more 4-wide chunk -------------------------------- */
.Lk_lt8:
        cmpq    $4, %rsi
        jb      .Lk_lt4
        VCHUNK
        ADV32
        subq    $4, %rsi

        /* --- 2-wide tail ------------------------------------------ */
.Lk_lt4:
        cmpq    $2, %rsi
        jb      .Lk_lt2
        XCHUNK
        ADV16
        subq    $2, %rsi

        /* --- scalar tail ------------------------------------------ */
.Lk_lt2:
        testq   %rsi, %rsi
        jz      .Lrow_done
        SCHUNK
        ADV8

.Lrow_done:
        /* skip the two boundary columns k = 0 and k = n-1  ->  +2 doubles */
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        addq    $16, %rdx
        addq    $16, %rcx

        decq    %rax
        jnz     .Lloop_j

        /* skip the boundary rows j = 0 and j = n-1  ->  +2*n doubles  */
        leaq    (%r8 ,%r12,2), %r8
        leaq    (%r9 ,%r12,2), %r9
        leaq    (%r10,%r12,2), %r10
        leaq    (%r11,%r12,2), %r11
        leaq    (%rdx,%r12,2), %rdx
        leaq    (%rcx,%r12,2), %rcx

        decq    %rbx
        jnz     .Lloop_i

        /* the array just written becomes the source of the next sweep */
        xchgq   %r13, %r14
        decq    %rdi
        jnz     .Lsweep

        /* --------------------------------------------------- return */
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
        .section .note.GNU-stack,"",@progbits
