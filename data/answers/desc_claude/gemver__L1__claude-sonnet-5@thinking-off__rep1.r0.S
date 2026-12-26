/* gemver:
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * SysV AMD64 calling convention on entry:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2
 *   r9  = v2
 *   [rsp+8]  = w   (after call, before any push)
 *   [rsp+16] = x
 *   [rsp+24] = y
 *   [rsp+32] = z
 */

.text
.globl gemver
.type gemver, @function
gemver:
    /* Load stack args BEFORE pushing anything (offsets relative to entry rsp) */
    movq    8(%rsp), %r10     /* w */
    movq    16(%rsp), %r11    /* x */

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 6 pushes = 48 bytes; plus return addr(8) => 56 before these pushes.
       Original args at entry: w at 8(%rsp), x at 16(%rsp), y at 24(%rsp), z at 32(%rsp).
       We already captured w,x above using entry-time offsets, but we still need y,z;
       capture them now relative to current rsp: current rsp = entry_rsp - 48.
       So y (was at entry_rsp+24) is now at (entry_rsp+24) = (current_rsp+48+24) = current_rsp+72.
       z was at entry_rsp+32 -> current_rsp+80.
    */
    movq    72(%rsp), %r12    /* y */  /* temporarily; will move to safe reg below */
    movq    80(%rsp), %r13    /* z */

    /* Now set up permanent registers.
       Plan:
         r15 = n
         r14 = A
         rbx = u1
         rbp = v1
         r9  = u2   (still holds entry u2, untouched so far)
         r8  = v2   (still holds entry v2, untouched so far)
         r10 = w   (already loaded)
         r11 = x   (already loaded)
         r12 = y   (already loaded)
         r13 = z   (already loaded)
         alpha -> xmm14 (scalar)
         beta  -> xmm15 (scalar)
       Note: rdi,rsi,rdx,rcx currently hold n, A, u1, v1 (entry values, untouched).
    */
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    movq    %rdi, %r15        /* n */
    movq    %rsi, %r14        /* A */
    movq    %rdx, %rbx        /* u1 */
    movq    %rcx, %rbp        /* v1 */
    /* u2 is in r8 (entry), v2 is in r9 (entry) - keep as is */

    testq   %r15, %r15
    jle     .Lskip_all

    /* ---------------------------------------------------------
     * Step 1: for i in [0,n): for j in [0,n):
     *   A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
     * --------------------------------------------------------- */
    xorq    %rax, %rax               /* i = 0 */
.Lstep1_outer:
    cmpq    %r15, %rax
    jge     .Lstep2_setup

    movsd   (%rbx,%rax,8), %xmm2     /* u1[i] */
    movsd   (%r8,%rax,8), %xmm3      /* u2[i] */

    movq    %rax, %rdx
    imulq   %r15, %rdx
    leaq    (%r14,%rdx,8), %rdx      /* &A[i][0] */

    xorq    %rcx, %rcx               /* j = 0 */
.Lstep1_inner:
    cmpq    %r15, %rcx
    jge     .Lstep1_inner_done

    movsd   (%rdx,%rcx,8), %xmm4     /* A[i][j] */
    movsd   (%rbp,%rcx,8), %xmm5     /* v1[j] */
    mulsd   %xmm2, %xmm5             /* u1[i]*v1[j] */
    addsd   %xmm5, %xmm4
    movsd   (%r9,%rcx,8), %xmm6      /* v2[j] */
    mulsd   %xmm3, %xmm6             /* u2[i]*v2[j] */
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lstep1_inner

.Lstep1_inner_done:
    incq    %rax
    jmp     .Lstep1_outer

    /* ---------------------------------------------------------
     * Step 2: for i in [0,n): x[i] += beta * sum_j A[j][i]*y[j]
     * --------------------------------------------------------- */
.Lstep2_setup:
    xorq    %rax, %rax               /* i = 0 */
.Lstep2_outer:
    cmpq    %r15, %rax
    jge     .Lstep3_setup

    xorpd   %xmm4, %xmm4             /* acc = 0 */
    xorq    %rcx, %rcx               /* j = 0 */
.Lstep2_inner:
    cmpq    %r15, %rcx
    jge     .Lstep2_inner_done

    movq    %rcx, %rdx
    imulq   %r15, %rdx
    addq    %rax, %rdx               /* j*n + i */
    movsd   (%r14,%rdx,8), %xmm5     /* A[j][i] */
    movsd   (%r12,%rcx,8), %xmm6     /* y[j] */
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4

    incq    %rcx
    jmp     .Lstep2_inner

.Lstep2_inner_done:
    mulsd   %xmm15, %xmm4            /* beta * sum */
    movsd   (%r11,%rax,8), %xmm5     /* x[i] */
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r11,%rax,8)

    incq    %rax
    jmp     .Lstep2_outer

    /* ---------------------------------------------------------
     * Step 3: for i in [0,n): x[i] += z[i]
     * --------------------------------------------------------- */
.Lstep3_setup:
    xorq    %rax, %rax
.Lstep3_loop:
    cmpq    %r15, %rax
    jge     .Lstep4_setup

    movsd   (%r11,%rax,8), %xmm4
    movsd   (%r13,%rax,8), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .Lstep3_loop

    /* ---------------------------------------------------------
     * Step 4: for i in [0,n): w[i] += alpha * sum_j A[i][j]*x[j]
     * --------------------------------------------------------- */
.Lstep4_setup:
    xorq    %rax, %rax               /* i = 0 */
.Lstep4_outer:
    cmpq    %r15, %rax
    jge     .Lskip_all

    movq    %rax, %rdx
    imulq   %r15, %rdx
    leaq    (%r14,%rdx,8), %rdx      /* &A[i][0] */

    xorpd   %xmm4, %xmm4             /* acc = 0 */
    xorq    %rcx, %rcx               /* j = 0 */
.Lstep4_inner:
    cmpq    %r15, %rcx
    jge     .Lstep4_inner_done

    movsd   (%rdx,%rcx,8), %xmm5     /* A[i][j] */
    movsd   (%r11,%rcx,8), %xmm6     /* x[j] */
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4

    incq    %rcx
    jmp     .Lstep4_inner

.Lstep4_inner_done:
    mulsd   %xmm14, %xmm4            /* alpha * sum */
    movsd   (%r10,%rax,8), %xmm5     /* w[i] */
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r10,%rax,8)

    incq    %rax
    jmp     .Lstep4_outer

.Lskip_all:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size gemver, .-gemver
