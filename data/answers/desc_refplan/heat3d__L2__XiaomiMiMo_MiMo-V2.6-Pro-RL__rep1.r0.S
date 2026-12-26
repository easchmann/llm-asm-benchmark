/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 :  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * One half step writes, for 1 <= i,j,k <= n-2,
 *
 *   X[i,j,k] = Y[i,j,k] + 0.125 * ( Di + Dj + Dk )
 *
 *   Di = Y[i+1,j,k] - 2*Y[i,j,k] + Y[i-1,j,k]      (likewise for j, k)
 *
 * A full step is two half steps (A -> B, then B -> A), so after
 * tsteps steps the result is back in A.  Boundary elements are never
 * written.  Element (i,j,k) lives at ((i*n + j)*n + k).
 *
 * Registers:
 *   rdi  remaining half steps        r15  8*n*n   (i-plane stride)
 *   rsi  n                          rax  src line (i,j)
 *   rdx  source base                r14  dst line (i,j)
 *   rcx  destination base           rbx  src line (i-1,j)
 *   r8   i                          rbp  src line (i+1,j)
 *   r9   j                          r12  src line (i,j-1)
 *   r10  k   (8*n while setting up) r13  src line (i,j+1)
 *   r11  loop bound / scratch       ymm15  0.125
 */

        .section .rodata
        .p2align 5
.LC0:
        .double 0.125, 0.125, 0.125, 0.125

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

        /* r15 = byte distance between two i planes = 8*n*n          */
        movq    %rsi, %r15
        imulq   %rsi, %r15
        shlq    $3, %r15

        /* number of half steps = 2*tsteps                           */
        leaq    (%rdi,%rdi), %rdi

        /* ymm15 = 0.125 in all four lanes                            */
        vmovupd .LC0(%rip), %ymm15

        .p2align 4
Lhalf:
        testq   %rdi, %rdi
        jz      Ldone

        movq    $1, %r8                 /* i = 1                      */
Li:
        leaq    -1(%rsi), %r11          /* n-1                        */
        cmpq    %r11, %r8
        jge     Li_end                  /* i >= n-1 -> i = n-2 done   */

        movq    $1, %r9                 /* j = 1                      */
Lj:
        leaq    -1(%rsi), %r11
        cmpq    %r11, %r9
        jge     Lj_end                  /* j >= n-1 -> j = n-2 done   */

        /* ---- line pointers --------------------------------------- */
        movq    %r8, %r11
        imulq   %rsi, %r11              /* i*n                        */
        addq    %r9, %r11               /* i*n + j                    */
        imulq   %rsi, %r11              /* (i*n + j)*n                */
        shlq    $3, %r11                /* byte offset of the line    */

        leaq    (%rdx,%r11), %rax       /* src (i,   j,   .)          */
        leaq    (%rcx,%r11), %r14       /* dst (i,   j,   .)          */
        movq    %rax, %rbx
        subq    %r15, %rbx              /* src (i-1, j,   .)          */
        leaq    (%rax,%r15), %rbp       /* src (i+1, j,   .)          */
        leaq    (,%rsi,8), %r10         /* 8*n                        */
        movq    %rax, %r12
        subq    %r10, %r12              /* src (i,   j-1, .)          */
        leaq    (%rax,%r10), %r13       /* src (i,   j+1, .)          */

        /* ---- vectorised k loop: 4 elements at a time -------------- */
        movq    %rsi, %r11
        subq    $2, %r11                /* n-2                        */
        andq    $-4, %r11
        incq    %r11                    /* 1 + ((n-2) & -4)           */
        movq    $1, %r10                /* k = 1                      */
        jmp     Lvec_test

        .p2align 4
Lvec:
        vmovupd  (%rax,%r10,8), %ymm0   /* c        (k .. k+3)        */
        vmovupd  (%rbx,%r10,8), %ymm1   /* i-1                       */
        vmovupd  (%rbp,%r10,8), %ymm2   /* i+1                       */
        vmovupd  (%r12,%r10,8), %ymm3   /* j-1                       */
        vmovupd  (%r13,%r10,8), %ymm4   /* j+1                       */
        vmovupd  -8(%rax,%r10,8), %ymm5 /* k-1                       */
        vmovupd  8(%rax,%r10,8), %ymm6  /* k+1                       */

        vaddpd   %ymm0, %ymm0, %ymm7    /* 2c                        */
        vsubpd   %ymm7, %ymm2, %ymm8    /* i+1 - 2c                  */
        vaddpd   %ymm1, %ymm8, %ymm8    /* Di                        */
        vsubpd   %ymm7, %ymm4, %ymm9    /* j+1 - 2c                  */
        vaddpd   %ymm3, %ymm9, %ymm9    /* Dj                        */
        vsubpd   %ymm7, %ymm6, %ymm10   /* k+1 - 2c                  */
        vaddpd   %ymm5, %ymm10, %ymm10  /* Dk                        */
        vaddpd   %ymm9, %ymm8, %ymm11   /* Di + Dj                   */
        vaddpd   %ymm10, %ymm11, %ymm11 /* + Dk                      */
        vmulpd   %ymm15, %ymm11, %ymm12 /* 0.125 * ...               */
        vaddpd   %ymm12, %ymm0, %ymm12  /* c + 0.125 * ...           */
        vmovupd  %ymm12, (%r14,%r10,8)

        addq     $4, %r10
Lvec_test:
        cmpq     %r11, %r10
        jl       Lvec

        /* ---- scalar tail ----------------------------------------- */
        leaq     -1(%rsi), %r11         /* n-1                       */
        jmp      Lsca_test

        .p2align 4
Lsca:
        vmovsd   (%rax,%r10,8), %xmm0
        vmovsd   (%rbx,%r10,8), %xmm1
        vmovsd   (%rbp,%r10,8), %xmm2
        vmovsd   (%r12,%r10,8), %xmm3
        vmovsd   (%r13,%r10,8), %xmm4
        vmovsd   -8(%rax,%r10,8), %xmm5
        vmovsd   8(%rax,%r10,8), %xmm6

        vaddsd   %xmm0, %xmm0, %xmm7
        vsubsd   %xmm7, %xmm2, %xmm8
        vaddsd   %xmm1, %xmm8, %xmm8    /* Di                        */
        vsubsd   %xmm7, %xmm4, %xmm9
        vaddsd   %xmm3, %xmm9, %xmm9    /* Dj                        */
        vsubsd   %xmm7, %xmm6, %xmm10
        vaddsd   %xmm5, %xmm10, %xmm10  /* Dk                        */
        vaddsd   %xmm9, %xmm8, %xmm11
        vaddsd   %xmm10, %xmm11, %xmm11
        vmulsd   %xmm15, %xmm11, %xmm12
        vaddsd   %xmm12, %xmm0, %xmm12
        vmovsd   %xmm12, (%r14,%r10,8)

        incq     %r10
Lsca_test:
        cmpq     %r11, %r10
        jl       Lsca

        incq     %r9                    /* next j                     */
        jmp      Lj
Lj_end:
        incq     %r8                    /* next i                     */
        jmp      Li

Li_end:
        /* swap source and destination for the next half step         */
        movq     %rdx, %r10
        movq     %rcx, %rdx
        movq     %r10, %rcx
        decq     %rdi
        jmp      Lhalf

Ldone:
        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbp
        popq     %rbx
        ret

        .size   heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
