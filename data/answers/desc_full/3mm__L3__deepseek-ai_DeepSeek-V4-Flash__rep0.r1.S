    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* store sizes in callee-saved registers */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* nl */
    movq    %r8, %rbx       /* nm */

    /* pointers from stack */
    movq    8(%rbp), %rdi   /* A */
    movq    16(%rbp), %rdx  /* B */
    movq    24(%rbp), %rcx  /* F */
    movq    32(%rbp), %r8   /* C */
    movq    40(%rbp), %r9   /* D */
    movq    48(%rbp), %rax  /* G */
    movq    %rax, %r10      /* G */

    /* save pointer to E from original r9 argument */
    /* But r9 was the E pointer, which is now lost. */
    /* We saved it in rsi earlier, but that's overwritten. */
    /* Let's save E pointer in r11 */
    movq    %r9, %r11       /* E pointer */

    /* ---- E = A*B ---- */
    xorl    %eax, %eax
.Li_loop:
    cmpq    %r12, %rax
    jge     .Li_done
    xorl    %r9d, %r9d      /* j */
.Lj_loop:
    cmpq    %r13, %r9
    jge     .Lj_done
    xorpd   %xmm0, %xmm0
    xorl    %r8d, %r8d      /* k */
.Lk_loop:
    cmpq    %r14, %r8
    jge     .Lk_done
    /* A[i*nk+k] */
    movq    %rax, %rsi
    imulq   %r14, %rsi
    addq    %r8, %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    /* B[k*nj+j] */
    movq    %r8, %rsi
    imulq   %r13, %rsi
    addq    %r9, %rsi
    movsd   (%rdx,%rsi,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r8
    jmp     .Lk_loop
.Lk_done:
    /* store E[i*nj+j] */
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %r9, %rsi
    movsd   %xmm0, (%r11,%rsi,8)
    incq    %r9
    jmp     .Lj_loop
.Lj_done:
    incq    %rax
    jmp     .Li_loop
.Li_done:

    /* ---- F = C*D (nj x nl) ---- */
    /* rbx still holds nm */
    xorl    %eax, %eax
.Li2_loop:
    cmpq    %r13, %rax      /* nj */
    jge     .Li2_done
    xorl    %r9d, %r9d      /* j over nl */
.Lj2_loop:
    cmpq    %r15, %r9
    jge     .Lj2_done
    xorpd   %xmm0, %xmm0
    xorl    %r8d, %r8d      /* k over nm */
.Lk2_loop:
    cmpq    %rbx, %r8
    jge     .Lk2_done
    /* C[i*nm+k] */
    movq    %rax, %rsi
    imulq   %rbx, %rsi
    addq    %r8, %rsi
    movsd   (%rcx,%rsi,8), %xmm1
    /* D[k*nl+j] */
    movq    %r8, %rsi
    imulq   %r15, %rsi
    addq    %r9, %rsi
    movsd   (%r9,%rsi,8), %xmm2   /* note: r9 is now D pointer */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r8
    jmp     .Lk2_loop
.Lk2_done:
    /* store F[i*nl+j] */
    movq    %rax, %rsi
    imulq   %r15, %rsi
    addq    %r9, %rsi
    movsd   %xmm0, (%rcx,%rsi,8)
    incq    %r9
    jmp     .Lj2_loop
.Lj2_done:
    incq    %rax
    jmp     .Li2_loop
.Li2_done:

    /* ---- G = E*F (ni x nl) ---- */
    /* E in r11, F in rcx, G in r10 */
    xorl    %eax, %eax
.Li3_loop:
    cmpq    %r12, %rax      /* ni */
    jge     .Li3_done
    xorl    %r9d, %r9d      /* j over nl */
.Lj3_loop:
    cmpq    %r15, %r9
    jge     .Lj3_done
    xorpd   %xmm0, %xmm0
    xorl    %r8d, %r8d      /* k over nj */
.Lk3_loop:
    cmpq    %r13, %r8
    jge     .Lk3_done
    /* E[i*nj+k] */
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %r8, %rsi
    movsd   (%r11,%rsi,8), %xmm1
    /* F[k*nl+j] */
    movq    %r8, %rsi
    imulq   %r15, %rsi
    addq    %r9, %rsi
    movsd   (%rcx,%rsi,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r8
    jmp     .Lk3_loop
.Lk3_done:
    /* store G[i*nl+j] */
    movq    %rax, %rsi
    imulq   %r15, %rsi
    addq    %r9, %rsi
    movsd   %xmm0, (%r10,%rsi,8)
    incq    %r9
    jmp     .Lj3_loop
.Lj3_done:
    incq    %rax
    jmp     .Li3_loop
.Li3_done:

    /* restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
