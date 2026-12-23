/*  mm3:  G = (A*B) * (C*D)
 *
 *      A: ni x nk   B: nk x nj        ->  E = A*B   (ni x nj)   [scratch]
 *      C: nj x nm   D: nm x nl        ->  F = C*D   (nj x nl)   [scratch]
 *      E: ni x nj   F: nj x nl        ->  G = E*F   (ni x nl)   [output]
 *
 *  All matrices are stored row major; element (i,j) of a matrix with c
 *  columns is at index i*c + j.  E and F may be used as scratch.
 *
 *  System V AMD64 ABI:
 *      rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E,
 *      8(rsp)=A  16(rsp)=B  24(rsp)=F  32(rsp)=C  40(rsp)=D  48(rsp)=G
 */

        .text

/* ------------------------------------------------------------------
 * generic kernel:  out = X * Y
 *
 *   on entry:
 *       %rbx = nrows ,  %r12 = ninner ,  %rbp = ncols
 *       %r13 = out   ,  %r14 = X      ,  %r15 = Y
 *
 *   The destination row is cleared and then accumulated in place.
 *   The vector part of the column loops processes 16/4 doubles.
 *
 *   clobbers: %rax %rcx %rdx %rsi %rdi %r8 %r9 %r10 %r11 and ymm0..ymm5
 * ------------------------------------------------------------------ */
        .macro  mmul

        xorq    %rax, %rax              /* row counter i            */
        movq    %r14, %rdx              /* X pointer (runs forward) */
        movq    %r13, %rcx              /* destination row pointer  */
1:
        cmpq    %rbx, %rax
        jge     11f

        movq    %r12, %rsi              /* k counter = ninner       */
        movq    %r15, %rdi              /* Y row pointer            */

        /* ----- clear the destination row ----- */
        vxorpd  %ymm2, %ymm2, %ymm2
        movq    %rcx, %r10
        movq    %rbp, %r8
2:
        cmpq    $4, %r8
        jl      3f
        vmovupd %ymm2, (%r10)
        addq    $32, %r10
        subq    $4, %r8
        jmp     2b
3:
        testq   %r8, %r8
        jz      4f
        vmovsd  %xmm2, (%r10)           /* store 8 bytes of zero    */
        addq    $8, %r10
        decq    %r8
        jmp     3b

        /* ----- k loop: dest[j] += X[i,k] * Y[k,j] ----- */
4:
        testq   %rsi, %rsi
        jz      9f
        vbroadcastsd (%rdx), %ymm0      /* all lanes = X[i,k]       */
        addq    $8, %rdx
        movq    %rcx, %r10              /* destination pointer      */
        movq    %rbp, %r9               /* column counter           */

        /* 16 columns at a time */
5:
        cmpq    $16, %r9
        jl      6f
        vmovupd (%rdi), %ymm1
        vmovupd 32(%rdi), %ymm3
        vmovupd 64(%rdi), %ymm4
        vmovupd 96(%rdi), %ymm5
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  (%r10), %ymm1, %ymm1
        vaddpd  32(%r10), %ymm3, %ymm3
        vaddpd  64(%r10), %ymm4, %ymm4
        vaddpd  96(%r10), %ymm5, %ymm5
        vmovupd %ymm1, (%r10)
        vmovupd %ymm3, 32(%r10)
        vmovupd %ymm4, 64(%r10)
        vmovupd %ymm5, 96(%r10)
        addq    $128, %r10
        addq    $128, %rdi
        subq    $16, %r9
        jmp     5b

        /* 4 columns at a time */
6:
        cmpq    $4, %r9
        jl      7f
        vmovupd (%rdi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r10), %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %r10
        addq    $32, %rdi
        subq    $4, %r9
        jmp     6b

        /* scalar remainder */
7:
        testq   %r9, %r9
        jz      8f
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r10), %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)
        addq    $8, %r10
        addq    $8, %rdi
        decq    %r9
        jmp     7b

8:
        decq    %rsi
        jmp     4b

        /* next row */
9:
        incq    %rax
        leaq    (%rcx,%rbp,8), %rcx     /* row stride = ncols*8     */
        jmp     1b

11:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /* save the sizes and E in locals */
        movq    %rdi, 0(%rsp)           /* ni                       */
        movq    %rsi, 8(%rsp)           /* nj                       */
        movq    %rdx, 16(%rsp)          /* nk                       */
        movq    %rcx, 24(%rsp)          /* nl                       */
        movq    %r8,  32(%rsp)          /* nm                       */
        movq    %r9,  40(%rsp)          /* E                        */
        /* stack arguments: A=120 B=128 F=136 C=144 D=152 G=160 (%rsp) */

        /* ============ E = A * B  : (ni x nk) * (nk x nj) ============ */
        movq    0(%rsp), %rbx           /* rows  = ni               */
        movq    8(%rsp), %rbp           /* cols  = nj               */
        movq    16(%rsp), %r12          /* inner = nk               */
        movq    40(%rsp), %r13          /* out   = E                */
        movq    120(%rsp), %r14         /* X     = A                */
        movq    128(%rsp), %r15         /* Y     = B                */
        mmul

        /* ============ F = C * D  : (nj x nm) * (nm x nl) ============ */
        movq    8(%rsp), %rbx           /* rows  = nj               */
        movq    24(%rsp), %rbp          /* cols  = nl               */
        movq    32(%rsp), %r12          /* inner = nm               */
        movq    136(%rsp), %r13         /* out   = F                */
        movq    144(%rsp), %r14         /* X     = C                */
        movq    152(%rsp), %r15         /* Y     = D                */
        mmul

        /* ============ G = E * F  : (ni x nj) * (nj x nl) ============ */
        movq    0(%rsp), %rbx           /* rows  = ni               */
        movq    24(%rsp), %rbp          /* cols  = nl               */
        movq    8(%rsp), %r12           /* inner = nj               */
        movq    160(%rsp), %r13         /* out   = G                */
        movq    40(%rsp), %r14          /* X     = E                */
        movq    136(%rsp), %r15         /* Y     = F                */
        mmul

        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
