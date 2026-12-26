/*
 * heat3d.S — 3D 7-point heat/ISO stencil (two full sweeps per time step).
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A and B are n x n x n arrays, element (i,j,k) stored at
 * ((i*n + j)*n + k).  Only interior points (1 <= i,j,k <= n-2) are
 * written; boundaries of both arrays are left untouched (they are
 * read as neighbors but never overwritten).  Each time step performs
 * TWO SEQUENTIAL FULL SWEEPS, in exactly this order:
 *
 *   pass 1: B(i,j,k) = 0.125*(A(i+1)-2*A(i,j,k)+A(i-1))
 *                     + 0.125*(A(j+1)-2*A(i,j,k)+A(j-1))
 *                     + 0.125*(A(k+1)-2*A(i,j,k)+A(k-1))
 *                     + A(i,j,k)             (A is not modified here)
 *
 *   pass 2: A(i,j,k) = same formula driven by the FULLY UPDATED B
 *                                (B is not modified here)
 *
 * It is essential that pass 1 completes over the whole grid before
 * pass 2 starts, because pass 2 must read the pass-1 values of B at
 * (i+1,j,k) and (i,j+1,k) as well.
 *
 * The inner k direction is vectorized with AVX (4 doubles per itera-
 * tion, unaligned loads/stores); the vector tail runs scalar.  Every
 * per-element floating-point operation is done in exactly the order
 * (and without FMA contraction) of the C reference, so results are
 * bit-identical to straightforward scalar C.  No AVX-512 is used, and
 * no external function is called.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

/*
 * STEN SRC, DST — sweep of one (i,j) k-line:
 *
 *   DST(i,j,k) = 0.125*(SRC(i+1,j,k) - 2.0*SRC(i,j,k) + SRC(i-1,j,k))
 *              + 0.125*(SRC(i,j+1,k) - 2.0*SRC(i,j,k) + SRC(i,j-1,k))
 *              + 0.125*(SRC(i,j,k+1) - 2.0*SRC(i,j,k) + SRC(i,j,k-1))
 *              + SRC(i,j,k)          for k = 1 .. n-2
 *
 * Inputs in registers:
 *   r14 = i, r15 = j, r12 = n, r13 = n*n
 *   ymm15 = 2.0 broadcast, ymm14 = 0.125 broadcast
 * Clobbers: rax, rcx, rsi, r8-r11, ymm0-ymm10 (r12-r15, rbp, rbx kept).
 */
.macro  STEN SRC, DST
        /* byte offset of element (i, j, 1) inside the array */
        movq    %r14, %rcx
        imulq   %r13, %rcx              /* i * n * n          */
        movq    %r15, %r11
        imulq   %r12, %r11              /* j * n              */
        addq    %r11, %rcx
        shlq    $3, %rcx                /* * sizeof(double)   */
        addq    $8, %rcx                /* k = 1              */
        leaq    (\SRC,%rcx), %rsi       /* center row, k = 1  */
        leaq    (\DST,%rcx), %rax       /* dest   row, k = 1  */
        movq    %r13, %r8
        shlq    $3, %r8
        addq    %rsi, %r8               /* row i+1 (i-plane)  */
        movq    %r13, %rcx
        shlq    $3, %rcx
        negq    %rcx
        leaq    (%rsi,%rcx), %r9        /* row i-1            */
        movq    %r12, %rcx
        shlq    $3, %rcx
        leaq    (%rsi,%rcx), %r11       /* row j+1            */
        negq    %rcx
        leaq    (%rsi,%rcx), %r10       /* row j-1            */
        movq    %r12, %rcx
        subq    $2, %rcx                /* interior k count   */

        /* ---- vector body: 4 k values per iteration ---- */
1:      cmpq    $4, %rcx
        jl      2f
        vmovupd (%rsi),  %ymm0          /* c             */
        vmovupd (%r8),   %ymm1          /* SRC(i+1)      */
        vmovupd (%r9),   %ymm2          /* SRC(i-1)      */
        vmovupd (%r11),  %ymm3          /* SRC(j+1)      */
        vmovupd (%r10),  %ymm4          /* SRC(j-1)      */
        vmovupd 8(%rsi), %ymm5          /* SRC(k+1)      */
        vmovupd -8(%rsi),%ymm6          /* SRC(k-1)      */
        vmulpd  %ymm15, %ymm0,  %ymm7   /* 2.0*c         */
        vsubpd  %ymm7,  %ymm1,  %ymm8
        vaddpd  %ymm2,  %ymm8,  %ymm8   /* s1            */
        vsubpd  %ymm7,  %ymm3,  %ymm9
        vaddpd  %ymm4,  %ymm9,  %ymm9   /* s2            */
        vsubpd  %ymm7,  %ymm5,  %ymm10
        vaddpd  %ymm6,  %ymm10, %ymm10  /* s3            */
        vmulpd  %ymm14, %ymm8,  %ymm8   /* 0.125*s1      */
        vmulpd  %ymm14, %ymm9,  %ymm9   /* 0.125*s2      */
        vaddpd  %ymm9,  %ymm8,  %ymm8   /* s1 + s2 terms */
        vmulpd  %ymm14, %ymm10, %ymm10  /* 0.125*s3      */
        vaddpd  %ymm10, %ymm8,  %ymm8
        vaddpd  %ymm0,  %ymm8,  %ymm8   /* + c           */
        vmovupd %ymm8,  (%rax)
        addq    $32, %rsi
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rax
        subq    $4, %rcx
        jmp     1b

        /* ---- scalar tail: leftover 1..3 k values ---- */
2:      testq   %rcx, %rcx
        jz      3f
        vmovsd  (%rsi),  %xmm0          /* c             */
        vmovsd  (%r8),   %xmm1          /* SRC(i+1)      */
        vmovsd  (%r9),   %xmm2          /* SRC(i-1)      */
        vmovsd  (%r11),  %xmm3          /* SRC(j+1)      */
        vmovsd  (%r10),  %xmm4          /* SRC(j-1)      */
        vmovsd  8(%rsi), %xmm5          /* SRC(k+1)      */
        vmovsd  -8(%rsi),%xmm6          /* SRC(k-1)      */
        vmulsd  %xmm15, %xmm0, %xmm7    /* 2.0*c         */
        vsubsd  %xmm7,  %xmm1, %xmm1
        vaddsd  %xmm2,  %xmm1, %xmm1    /* s1            */
        vsubsd  %xmm7,  %xmm3, %xmm3
        vaddsd  %xmm4,  %xmm3, %xmm3    /* s2            */
        vsubsd  %xmm7,  %xmm5, %xmm5
        vaddsd  %xmm6,  %xmm5, %xmm5    /* s3            */
        vmulsd  %xmm14, %xmm1, %xmm1    /* 0.125*s1      */
        vmulsd  %xmm14, %xmm3, %xmm3    /* 0.125*s2      */
        vaddsd  %xmm3,  %xmm1, %xmm1
        vmulsd  %xmm14, %xmm5, %xmm5    /* 0.125*s3      */
        vaddsd  %xmm5,  %xmm1, %xmm1
        vaddsd  %xmm0,  %xmm1, %xmm1    /* + c           */
        vmovsd  %xmm1,  (%rax)
        addq    $8, %rsi
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        decq    %rcx
        jnz     2b
3:
.endm

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps   rsi = n   rdx = A   rcx = B
 */
        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %rbx              /* A                  */
        movq    %rcx, %rbp              /* B                  */
        movq    %rsi, %r12              /* n                  */
        movq    %rsi, %r13
        imulq   %rsi, %r13              /* n*n                */

        testq   %rdi, %rdi
        je      .Ldone

        vbroadcastsd .LCtwo(%rip),   %ymm15   /* 2.0    */
        vbroadcastsd .LCeighth(%rip),%ymm14   /* 0.125  */

.Ltime:
        /* ---- pass 1: whole-grid sweep B = stencil(A) ----
         * must finish completely before pass 2, so that pass 2 sees
         * updated B(i+1,j,k) and B(i,j+1,k) everywhere.            */
        movq    $1, %r14                /* i = 1              */
.Li1:
        leaq    -1(%r12), %rax          /* n - 1              */
        cmpq    %rax, %r14
        jge     .Lpass2                 /* while (i < n-1)    */
        movq    $1, %r15                /* j = 1              */
.Lj1:
        leaq    -1(%r12), %rax
        cmpq    %rax, %r15
        jge     .Lj1end                 /* while (j < n-1)    */
        STEN    %rbx, %rbp              /* B(i,j,*) = f(A)    */
        incq    %r15
        jmp     .Lj1
.Lj1end:
        incq    %r14
        jmp     .Li1

        /* ---- pass 2: whole-grid sweep A = stencil(B) ---- */
.Lpass2:
        movq    $1, %r14                /* i = 1              */
.Li2:
        leaq    -1(%r12), %rax
        cmpq    %rax, %r14
        jge     .Lendstep               /* while (i < n-1)    */
        movq    $1, %r15                /* j = 1              */
.Lj2:
        leaq    -1(%r12), %rax
        cmpq    %rax, %r15
        jge     .Lj2end                 /* while (j < n-1)    */
        STEN    %rbp, %rbx              /* A(i,j,*) = f(B)    */
        incq    %r15
        jmp     .Lj2
.Lj2end:
        incq    %r14
        jmp     .Li2

.Lendstep:
        decq    %rdi                    /* one time step done */
        jnz     .Ltime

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
        .p2align 5
.LCtwo:
        .double 2.0
.LCeighth:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
