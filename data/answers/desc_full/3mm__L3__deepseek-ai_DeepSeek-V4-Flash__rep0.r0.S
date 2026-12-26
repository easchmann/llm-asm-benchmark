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

    /* store sizes */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* nl */
    movq    %r8, %rbx       /* nm */
    movq    %r9, %rsi       /* E */

    /* pointers: A,B,F,C,D,G */
    movq    8(%rbp), %rdi   /* A */
    movq    16(%rbp), %rdx  /* B */
    movq    24(%rbp), %rcx  /* F */
    movq    32(%rbp), %r8   /* C */
    movq    40(%rbp), %r9   /* D */
    movq    48(%rbp), %rax  /* G */
    movq    %rax, %r10      /* G */

    /* ---- E = A*B ---- */
    xorl    %eax, %eax
.Li_loop:
    cmpq    %r12, %rax
    jge     .Li_done
    movq    %rax, %r11
    xorl    %ebx, %ebx
.Lj_loop:
    cmpq    %r13, %rbx
    jge     .Lj_done
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lk_loop:
    cmpq    %r14, %rcx
    jge     .Lk_done
    /* A[i*nk+k] */
    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    movsd   (%rdi,%rax,8), %xmm1
    /* B[k*nj+j] */
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop
.Lk_done:
    /* store E */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    movsd   %xmm0, (%rsi,%rax,8)
    incq    %rbx
    jmp     .Lj_loop
.Lj_done:
    incq    %rax
    jmp     .Li_loop
.Li_done:

    /* ---- F = C*D (nj x nl) ---- */
    /* rbx still holds nm, keep it */
    xorl    %eax, %eax
.Li2_loop:
    cmpq    %r13, %rax      /* nj */
    jge     .Li2_done
    movq    %rax, %r11      /* i */
    xorl    %ebx, %ebx      /* j over nl */
.Lj2_loop:
    cmpq    %r15, %rbx
    jge     .Lj2_done
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx      /* k over nm */
.Lk2_loop:
    cmpq    %rbx, %rdx      /* rbx = nm */
    jge     .Lk2_done
    /* C[i*nm+k] */
    movq    %r11, %rax
    imulq   %rbx, %rax
    addq    %rdx, %rax
    movsd   (%r8,%rax,8), %xmm1
    /* D[k*nl+j] */
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lk2_loop
.Lk2_done:
    /* store F */
    movq    %r11, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rbx
    jmp     .Lj2_loop
.Lj2_done:
    incq    %rax
    jmp     .Li2_loop
.Li2_done:

    /* ---- G = E*F (ni x nl) ---- */
    /* E in rsi, F in rcx, G in r10 */
    xorl    %eax, %eax
.Li3_loop:
    cmpq    %r12, %rax      /* ni */
    jge     .Li3_done
    movq    %rax, %r11      /* i */
    xorl    %ebx, %ebx      /* j over nl */
.Lj3_loop:
    cmpq    %r15, %rbx
    jge     .Lj3_done
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx      /* k over nj */
.Lk3_loop:
    cmpq    %r13, %rdx
    jge     .Lk3_done
    /* E[i*nj+k] */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    movsd   (%rsi,%rax,8), %xmm1
    /* F[k*nl+j] */
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lk3_loop
.Lk3_done:
    /* store G */
    movq    %r11, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rbx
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
