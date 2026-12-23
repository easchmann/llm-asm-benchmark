/*
 * heat3d - 3D 7-point Jacobi heat stencil (PolyBench "heat-3d" kernel)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Repeat tsteps times:
 *   interior:  B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                         + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                         + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *                         + A[i][j][k];
 *   interior:  A[i][j][k] = <same stencil, reading B>;
 *
 * Arrays are n*n*n doubles, element (i,j,k) at (i*n + j)*n + k.
 * Boundaries (index 0 or n-1 in any dimension) are never written.
 *
 * Vectorised along k with AVX (4 doubles per iteration) plus a scalar
 * tail.  The arithmetic is performed in exactly the same order as the C
 * reference (three per-axis terms, each scaled by 0.125, then the centre
 * value added last), so results are bit-for-bit identical to the scalar
 * reference implementation.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

/* ------------------------------------------------------------------
 * SWEEP macro: one full stencil pass  src (%r10)  ->  dst (%r11)
 *
 * Fixed inputs (set up in heat3d, preserved by the macro):
 *   %r10 = src base            %r11 = dst base
 *   %r12 =  sj =  n*8          %r15 = -sj
 *   %r13 =  si =  n*n*8        %r8  = -si
 *   %r14 =  m  =  n-2          %r9  =  si - m*sj   (plane fix-up)
 *   %ymm13 = -2.0              %ymm14 = 0.125
 *
 * Clobbers: %rax %rbx %rbp %rcx %rsi %rdi %rdx, %ymm0-%ymm7
 * ------------------------------------------------------------------ */
        .macro  SWEEP
        mov     %r14, %rbx              /* i counter = n-2            */
        mov     %r13, %rsi              /* byte offset of (1,1,1)     */
        add     %r12, %rsi
        add     $8, %rsi
        mov     %rsi, %rax
        add     %r10, %rsi              /* src row anchor             */
        add     %r11, %rax              /* dst row anchor             */

1:      /* ---------------- i plane ---------------- */
        mov     %r14, %rbp              /* j counter = n-2            */

2:      /* ---------------- j row ------------------ */
        mov     %rsi, %rdi              /* working src pointer        */
        mov     %rax, %rdx              /* working dst pointer        */
        mov     %r14, %rcx              /* k counter = n-2            */
        cmp     $4, %rcx
        jb      4f

3:      /* ------- 4 doubles at a time (AVX) ------- */
        vmovupd (%rdi), %ymm0                   /* centre             */
        vmulpd  %ymm13, %ymm0, %ymm7            /* -2 * centre        */

        vmovupd (%rdi,%r13), %ymm1              /* i+1                */
        vaddpd  %ymm7, %ymm1, %ymm1
        vaddpd  (%rdi,%r8), %ymm1, %ymm1        /* i-1                */
        vmulpd  %ymm14, %ymm1, %ymm1            /* * 0.125            */

        vmovupd (%rdi,%r12), %ymm2              /* j+1                */
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  (%rdi,%r15), %ymm2, %ymm2       /* j-1                */
        vmulpd  %ymm14, %ymm2, %ymm2

        vmovupd 8(%rdi), %ymm3                  /* k+1                */
        vaddpd  %ymm7, %ymm3, %ymm3
        vaddpd  -8(%rdi), %ymm3, %ymm3          /* k-1                */
        vmulpd  %ymm14, %ymm3, %ymm3

        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)

        add     $32, %rdi
        add     $32, %rdx
        sub     $4, %rcx
        cmp     $4, %rcx
        jae     3b

4:      test    %rcx, %rcx
        jz      6f

5:      /* --------------- scalar tail ------------- */
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm7

        vmovsd  (%rdi,%r13), %xmm1
        vaddsd  %xmm7, %xmm1, %xmm1
        vaddsd  (%rdi,%r8), %xmm1, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1

        vmovsd  (%rdi,%r12), %xmm2
        vaddsd  %xmm7, %xmm2, %xmm2
        vaddsd  (%rdi,%r15), %xmm2, %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2

        vmovsd  8(%rdi), %xmm3
        vaddsd  %xmm7, %xmm3, %xmm3
        vaddsd  -8(%rdi), %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3

        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)

        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jnz     5b

6:      add     %r12, %rsi              /* advance to next j row      */
        add     %r12, %rax
        dec     %rbp
        jnz     2b

        add     %r9, %rsi               /* advance to next i plane    */
        add     %r9, %rax
        dec     %rbx
        jnz     1b
        .endm

/* ------------------------------------------------------------------ */
/* rdi = tsteps, rsi = n, rdx = A, rcx = B                            */
/* ------------------------------------------------------------------ */
heat3d:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp               /* slots: tsteps, A, B        */

        cmp     $3, %rsi
        jl      .Lret                   /* no interior points at all  */
        test    %rdi, %rdi
        jle     .Lret

        mov     %rdi, 0(%rsp)           /* tsteps                     */
        mov     %rdx, 8(%rsp)           /* A                          */
        mov     %rcx, 16(%rsp)          /* B                          */

        /* strides and extents */
        mov     %rsi, %r12
        shl     $3, %r12                /* sj = n*8                   */
        mov     %r12, %r13
        imul    %rsi, %r13              /* si = n*n*8                 */
        mov     %rsi, %r14
        sub     $2, %r14                /* m  = n-2                   */

        mov     %r12, %r15
        neg     %r15                    /* -sj                        */
        mov     %r13, %r8
        neg     %r8                     /* -si                        */

        mov     %r14, %r9
        imul    %r12, %r9               /* m*sj                       */
        neg     %r9
        add     %r13, %r9               /* si - m*sj                  */

        vbroadcastsd .Lcm2(%rip), %ymm13        /* -2.0               */
        vbroadcastsd .Lc125(%rip), %ymm14       /*  0.125             */

.Ltloop:
        /* ---- A -> B ---- */
        mov     8(%rsp), %r10
        mov     16(%rsp), %r11
        SWEEP

        /* ---- B -> A ---- */
        mov     16(%rsp), %r10
        mov     8(%rsp), %r11
        SWEEP

        decq    0(%rsp)
        jnz     .Ltloop

        vzeroupper
.Lret:
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata.cst8,"aM",@progbits,8
        .align  8
.Lcm2:  .double -2.0
.Lc125: .double 0.125

        .section .note.GNU-stack,"",@progbits
