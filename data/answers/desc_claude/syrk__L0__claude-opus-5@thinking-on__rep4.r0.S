/* syrk: C := beta*C + alpha*A*A^T  (lower triangle only, incl. diagonal)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * The floating point operation order (and hence the exact rounding) of the
 * reference code is preserved: every element C[i][j] is first multiplied by
 * beta, then the products (alpha*A[i][k])*A[j][k] are added one at a time in
 * increasing k order.  Vectorisation is done over j (4 elements at a time)
 * and the i loop is unrolled 4x so that four independent accumulator chains
 * hide the latency of the dependent vaddpd chain.  A 4 x KB block of A is
 * transposed into a stack buffer so that the j-side operand can be loaded
 * contiguously.
 *
 * Stack frame (relative to the aligned %rsp):
 *      0 .. 4095   transposed A block  (KB = 128 rows of 4 doubles)
 *      4096        n
 *      4104        m
 *      4112        C
 *      4120        A
 *      4128        remainder count r
 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $4288, %rsp
    andq    $-32, %rsp

    vmovapd %xmm0, %xmm15              /* alpha (scalar)        */
    vbroadcastsd %xmm1, %ymm14         /* beta  (broadcast)     */

    testq   %rdi, %rdi
    jle     .Lepilogue

    movq    %rdi, 4096(%rsp)           /* n */
    movq    %rsi, 4104(%rsp)           /* m */
    movq    %rdx, 4112(%rsp)           /* C */
    movq    %rcx, 4120(%rsp)           /* A */

    movq    %rsi, %r12
    shlq    $3, %r12                   /* m8  = m*8   */
    movq    %rdi, %r13
    shlq    $3, %r13                   /* n8  = n*8   */
    leaq    (%r12,%r12), %r14          /* 2*m8 */
    leaq    (%r14,%r12), %r15          /* 3*m8 */

/* ---------------------------------------------------------------- */
/* Pass 1:  C[i][0..i] *= beta                                      */
/* ---------------------------------------------------------------- */
    movq    %rdx, %rax                 /* row pointer */
    xorq    %r8, %r8                   /* i = 0 */
.Lb_i:
    cmpq    %rdi, %r8
    jge     .Lb_done
    leaq    1(%r8), %r10               /* cnt = i+1 */
    movq    %rax, %r11                 /* p */
.Lb_v:
    cmpq    $4, %r10
    jl      .Lb_s
    vmulpd  (%r11), %ymm14, %ymm0
    vmovupd %ymm0, (%r11)
    addq    $32, %r11
    subq    $4, %r10
    jmp     .Lb_v
.Lb_s:
    testq   %r10, %r10
    jz      .Lb_next
.Lb_s1:
    vmulsd  (%r11), %xmm14, %xmm0
    vmovsd  %xmm0, (%r11)
    addq    $8, %r11
    decq    %r10
    jnz     .Lb_s1
.Lb_next:
    addq    %r13, %rax
    incq    %r8
    jmp     .Lb_i
.Lb_done:

/* ---------------------------------------------------------------- */
/* Pass 2a: aligned 4-wide j blocks  (j0 .. j0+3, all <= i)         */
/* ---------------------------------------------------------------- */
    xorq    %r8, %r8                   /* j0 = 0 */
.Lj0:
    leaq    4(%r8), %rax
    cmpq    4096(%rsp), %rax           /* j0+4 <= n ? */
    jg      .Lmain_done
    xorq    %r9, %r9                   /* k0 = 0 */
.Lk0:
    cmpq    4104(%rsp), %r9            /* k0 < m ? */
    jge     .Lk0_done
    movq    4104(%rsp), %r10
    subq    %r9, %r10                  /* m - k0 */
    cmpq    $128, %r10
    jle     .Lkw_ok
    movq    $128, %r10                 /* kw = min(128, m-k0) */
.Lkw_ok:

    /* ---- transpose A[j0..j0+3][k0..k0+kw-1] into buffer ---- */
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%rax,%r9,8), %rax         /* s0 = A + j0*m8 + k0*8 */
    movq    %rsp, %rbx
    movq    %r10, %r11
.Ltr:
    vmovsd  (%rax), %xmm0
    vmovhpd (%rax,%r12), %xmm0, %xmm0
    vmovsd  (%rax,%r14), %xmm1
    vmovhpd (%rax,%r15), %xmm1, %xmm1
    vmovapd %xmm0, (%rbx)
    vmovapd %xmm1, 16(%rbx)
    addq    $8, %rax
    addq    $32, %rbx
    decq    %r11
    jnz     .Ltr

    /* ---- i loop: i = j0+3 .. n-1 ---- */
    leaq    3(%r8), %r11
.Li4:
    leaq    4(%r11), %rsi
    cmpq    4096(%rsp), %rsi           /* i+4 <= n ? */
    jg      .Li1
    movq    4112(%rsp), %rdx
    movq    %r11, %rdi
    imulq   %r13, %rdi
    addq    %rdi, %rdx
    leaq    (%rdx,%r8,8), %rdx         /* &C[i][j0] */
    leaq    (%rdx,%r13,2), %rdi
    addq    %r13, %rdi                 /* &C[i+3][j0] */
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%rax,%r9,8), %rax         /* &A[i][k0] */
    vmovupd (%rdx), %ymm0
    vmovupd (%rdx,%r13), %ymm1
    vmovupd (%rdx,%r13,2), %ymm2
    vmovupd (%rdi), %ymm3
    movq    %rsp, %rbx
    movq    %r10, %rsi
.Lk4:
    vmovapd (%rbx), %ymm4
    vmulsd  (%rax), %xmm15, %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulsd  (%rax,%r12), %xmm15, %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulsd  (%rax,%r14), %xmm15, %xmm7
    vbroadcastsd %xmm7, %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulsd  (%rax,%r15), %xmm15, %xmm8
    vbroadcastsd %xmm8, %ymm8
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    $8, %rax
    addq    $32, %rbx
    decq    %rsi
    jnz     .Lk4
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, (%rdx,%r13)
    vmovupd %ymm2, (%rdx,%r13,2)
    vmovupd %ymm3, (%rdi)
    addq    $4, %r11
    jmp     .Li4

.Li1:                                   /* up to 3 remaining rows */
    cmpq    4096(%rsp), %r11
    jge     .Li_done
    movq    4112(%rsp), %rdx
    movq    %r11, %rdi
    imulq   %r13, %rdi
    addq    %rdi, %rdx
    leaq    (%rdx,%r8,8), %rdx
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%rax,%r9,8), %rax
    vmovupd (%rdx), %ymm0
    movq    %rsp, %rbx
    movq    %r10, %rsi
.Lk1:
    vmulsd  (%rax), %xmm15, %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  (%rbx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $8, %rax
    addq    $32, %rbx
    decq    %rsi
    jnz     .Lk1
    vmovupd %ymm0, (%rdx)
    incq    %r11
    jmp     .Li1
.Li_done:
    addq    $128, %r9
    jmp     .Lk0
.Lk0_done:
    addq    $4, %r8
    jmp     .Lj0
.Lmain_done:

/* ---------------------------------------------------------------- */
/* Pass 2b: leftover elements  j in [ (i+1)&~3 , i ]  (0..3 of them) */
/*          handled with three independent scalar chains            */
/* ---------------------------------------------------------------- */
    movq    4112(%rsp), %rdx           /* C */
    xorq    %r11, %r11                 /* i = 0 */
.Lrem_i:
    cmpq    4096(%rsp), %r11
    jge     .Lrem_done
    leaq    1(%r11), %rax
    movq    %rax, %r8
    andq    $3, %r8                    /* r = (i+1)&3 */
    jz      .Lrem_next
    subq    %r8, %rax                  /* J = i+1-r  (= ja) */
    movq    %r8, 4128(%rsp)
    leaq    1(%rax), %r9               /* jb = min(J+1, i) */
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    leaq    2(%rax), %r10              /* jc = min(J+2, i) */
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    movq    %r11, %rbx
    imulq   %r13, %rbx
    addq    %rdx, %rbx                 /* &C[i][0] */
    vmovsd  (%rbx,%rax,8), %xmm0
    vmovsd  (%rbx,%r9,8), %xmm1
    vmovsd  (%rbx,%r10,8), %xmm2
    movq    %r11, %r14
    imulq   %r12, %r14
    addq    %rcx, %r14                 /* &A[i][0]  */
    movq    %rax, %r15
    imulq   %r12, %r15
    addq    %rcx, %r15                 /* &A[ja][0] */
    movq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rcx, %rdi                 /* &A[jb][0] */
    movq    %r10, %rsi
    imulq   %r12, %rsi
    addq    %rcx, %rsi                 /* &A[jc][0] */
    movq    4104(%rsp), %r8            /* k counter = m */
.Lrem_k:
    vmulsd  (%r14), %xmm15, %xmm3      /* t = alpha*A[i][k] */
    vmulsd  (%r15), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  (%rdi), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  (%rsi), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    addq    $8, %r14
    addq    $8, %r15
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r8
    jnz     .Lrem_k
    vmovsd  %xmm0, (%rbx,%rax,8)
    movq    4128(%rsp), %r8
    cmpq    $2, %r8
    jl      .Lrem_next
    vmovsd  %xmm1, (%rbx,%r9,8)
    cmpq    $3, %r8
    jl      .Lrem_next
    vmovsd  %xmm2, (%rbx,%r10,8)
.Lrem_next:
    incq    %r11
    jmp     .Lrem_i
.Lrem_done:

.Lepilogue:
    vzeroupper
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
