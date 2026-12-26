/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * System V AMD64:  %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
 *
 * Only the strictly below-diagonal entries A[k][i] (k > i) participate, so
 *
 *      B[i][:] = alpha * ( B[i][:] + sum_{k=i+1}^{m-1} A[k][i] * B[k][:] ),
 *
 * and every B[k][:] on the right-hand side is still unmodified when B[i][:]
 * is formed (k > i).  Hence the reference triple loop is exactly equivalent to
 * the sequence of rank-1 updates
 *
 *      for k = 0 .. m-1
 *          for i = 0 .. k-1
 *              B[i][:] += A[k][i] * B[k][:]      // B[k][:] is still original
 *      B *= alpha
 *
 * The additions for a fixed (i,j) then occur in exactly the order
 * k = i+1, i+2, ... just like the reference loops (mul then add, double
 * precision, no FMA, no reassociation), so the results are bit-identical.
 * For every (k,i) pair the update is an axpy of length n over contiguous
 * memory in B, which is vectorised with 256-bit AVX loads/stores.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %r12

        /* ---- setup -------------------------------------------------- */
        vmovapd %xmm0, %xmm15              /* xmm15 = alpha (kept to the end) */

        leaq    (,%rsi,8), %rax            /* %rax = 8*n : row stride of B    */
        leaq    (,%rdi,8), %r9             /* %r9  = 8*m : row stride of A    */
        movq    %rcx, %r8                  /* %r8  = &B[0][0]  (base of B)    */
        imulq   %rsi, %rdi                 /* %rdi = m*n                      */
        leaq    (%r8,%rdi,8), %rbx         /* %rbx = one past the end of B    */

        /* outer loop: k = 0 .. m-1
         *   %rcx = &B[k][0]      %rdx = &A[k][0]
         */
.Lk_loop:
        cmpq    %rbx, %rcx
        jae     .Lk_done

        movq    %r8,  %r10                 /* %r10 = &B[i][0] , i = 0         */
        movq    %rdx, %r11                 /* %r11 = &A[k][i]                 */

.Li_loop:
        cmpq    %rcx, %r10                 /* rows i = 0 .. k-1               */
        jae     .Li_done

        /* ---- B[i][0:n] += A[k][i] * B[k][0:n] --------------------------- */
        vbroadcastsd (%r11), %ymm0         /* %ymm0 = A[k][i], all 4 lanes    */

        movq    %r10, %rdi                 /* %rdi = dst                      */
        movq    %rcx, %rsi                 /* %rsi = src                      */
        movq    %rax, %r12                 /* %r12 = bytes still to do        */

        .p2align 4
.Lw8:   cmpq    $64, %r12                  /* 8 doubles at a time             */
        jb      .Lw4
        vmovupd  (%rsi),      %ymm1
        vmovupd  32(%rsi),    %ymm2
        vmovupd  (%rdi),      %ymm3
        vmovupd  32(%rdi),    %ymm4
        vmulpd   %ymm0, %ymm1, %ymm1       /* ymm1 = a*src                    */
        vmulpd   %ymm0, %ymm2, %ymm2
        vaddpd   %ymm3, %ymm1, %ymm3       /* ymm3 = dst + a*src              */
        vaddpd   %ymm4, %ymm2, %ymm4
        vmovupd  %ymm3, (%rdi)
        vmovupd  %ymm4, 32(%rdi)
        addq     $64, %rdi
        addq     $64, %rsi
        subq     $64, %r12
        jmp      .Lw8

.Lw4:   cmpq    $32, %r12                  /* 4 doubles                       */
        jb      .Lw2
        vmovupd  (%rsi), %ymm1
        vmovupd  (%rdi), %ymm2
        vmulpd   %ymm0, %ymm1, %ymm1
        vaddpd   %ymm2, %ymm1, %ymm2
        vmovupd  %ymm2, (%rdi)
        addq     $32, %rdi
        addq     $32, %rsi
        subq     $32, %r12

.Lw2:   cmpq    $16, %r12                  /* 2 doubles                       */
        jb      .Lw1
        vmovupd  (%rsi), %xmm1
        vmovupd  (%rdi), %xmm2
        vmulpd   %xmm0, %xmm1, %xmm1
        vaddpd   %xmm2, %xmm1, %xmm2
        vmovupd  %xmm2, (%rdi)
        addq     $16, %rdi
        addq     $16, %rsi
        subq     $16, %r12

.Lw1:   testq    %r12, %r12                /* 1 double (at most)              */
        jz       .Lrow_done
        vmovsd   (%rsi), %xmm1
        vmovsd   (%rdi), %xmm2
        vmulsd   %xmm0, %xmm1, %xmm1
        vaddsd   %xmm2, %xmm1, %xmm2
        vmovsd   %xmm2, (%rdi)

.Lrow_done:
        addq    %rax, %r10                 /* next row i                      */
        addq    $8,   %r11                 /* next &A[k][i]                   */
        jmp     .Li_loop

.Li_done:
        addq    %rax, %rcx                 /* next row k of B                 */
        addq    %r9,  %rdx                 /* next row k of A                 */
        jmp     .Lk_loop

.Lk_done:
        /* ---- final scaling: B = alpha * B ------------------------------ */
        vbroadcastsd %xmm15, %ymm0
        movq    %r8,  %rdi
        movq    %rbx, %rsi

        .p2align 4
.Ls_loop:
        leaq    32(%rdi), %r12
        cmpq    %rsi, %r12
        ja      .Ls_tail
        vmovupd (%rdi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        addq    $32, %rdi
        jmp     .Ls_loop

.Ls_tail:                                   /* 0 .. 24 bytes left              */
        cmpq    %rsi, %rdi
        jae     .Ls_done
        leaq    16(%rdi), %r12
        cmpq    %rsi, %r12
        ja      .Ls_one
        vmovupd (%rdi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rdi)
        addq    $16, %rdi

.Ls_one:
        cmpq    %rsi, %rdi
        jae     .Ls_done
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)

.Ls_done:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
