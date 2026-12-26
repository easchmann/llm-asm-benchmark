    .text
    .globl mm3

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Now stack layout:
       0(%rsp) = r15 (saved)
       8(%rsp) = r14 (saved)
       16(%rsp) = r13 (saved)
       24(%rsp) = r12 (saved)
       32(%rsp) = rbx (saved)
       40(%rsp) = rbp (saved)
       48(%rsp) = return address
       56(%rsp) = A
       64(%rsp) = B
       72(%rsp) = F
       80(%rsp) = C
       88(%rsp) = D
       96(%rsp) = G
    */

    /* Save parameters which might get clobbered */
    /* We'll keep them in callee-saved registers */
    movq    %rdi, %rbp              /* ni */
    movq    %rsi, %r12              /* nj */
    movq    %rdx, %r13              /* nk */
    movq    %rcx, %r14              /* nl */
    movq    %r8,  %r15              /* nm */
    movq    %r9,  %r9               /* E stays in r9 */

    /* Load pointers */
    movq    56(%rsp), %rax          /* A */
    movq    64(%rsp), %rbx          /* B */
    movq    72(%rsp), %rcx          /* F */  -> need to store F
    movq    80(%rsp), %rdx          /* C */
    movq    88(%rsp), %rsi          /* D */
    movq    96(%rsp), %rdi          /* G */

    /* Store key pointers in callee-saved registers */
    movq    %rax, %r8               /* A */
    movq    %rbx, %r11              /* B */
    movq    %rcx, %r9               /* F (use E reg for F since E was in r9, but we'll resave) */
    movq    %rcx, %r9               /* F */
    movq    %rdx, %r10              /* C */
    movq    %rsi, %r11              /* D */

    /* Save all pointers on stack for later use */
    /* Actually, let's just use callee-saved regs for everything */
    /* r12=nj, r13=nk, r14=nl, r15=nm, rbp=ni */
    /* r8=A, rbx=B, r9=F, r10=C, r11=D, rdi=G */
    
    /* Store the pointers in callee-saved regs */
    movq    56(%rsp), %r8           /* A */
    movq    64(%rsp), %rbx          /* B */
    movq    72(%rsp), %r9           /* F */
    movq    80(%rsp), %r10          /* C */
    movq    88(%rsp), %r11          /* D */
    movq    96(%rsp), %rdi          /* G */

    /* Save rdi (G) into callee-saved since we need rdi */
    movq    %rdi, %rdi              /* keep G in rdi */

    /* ------------------------------------------------------------ */
    /* 1. E = A * B : ni x nk times nk x nj -> ni x nj */
    /* p=ni(rbp), r=nk(r13), q=nj(r12) */
    /* r8=A, rbx=B, E was passed in r9, but we overwrote r9 with F */
    /* Need to save E pointer somewhere */
    /* Wait - E was passed in r9, and I overwrote r9 with F */
    /* Let me fix this */

    /* Actually the issue is I need E for product 1 and F for product 2
       and E,F for product 3 */
    /* Let me redo this properly with correct register management */

    /* Reload E pointer - E was passed in r9 but we saved F in r9 */
    /* We need to keep E somewhere */
    /* Let me use rdi for G, and save E in rbp, etc. */

    /* I'll redo from the start */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* delta = 48 */
    /* Parameters:
       rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
       stack: 48+8=A, 48+16=B, 48+24=F, 48+32=C, 48+40=D, 48+48=G
       which is 56,64,72,80,88,96(%rsp)
    */

    /* Save parameters in callee-saved */
    movq    %rdi, %rbp              /* ni */
    movq    %rsi, %r12              /* nj */
    movq    %rdx, %r13              /* nk */
    movq    %rcx, %r14              /* nl */
    movq    %r8,  %r15              /* nm */
    /* E stays in r9 for now, but we'll move it later if needed */

    /* Load pointers */
    movq    56(%rsp), %rax          /* A */
    movq    64(%rsp), %rdx          /* B */
    movq    72(%rsp), %rcx          /* F */
    movq    80(%rsp), %rsi          /* C */
    movq    88(%rsp), %rdi          /* D */
    movq    96(%rsp), %r8           /* G */

    /* Save pointers in available registers */
    /* r9=E, r10=?, r11=?, rdi=G, rsi=C, rcx=F, rdx=B, rax=A */
    /* Let's use: 
       r9  = E
       r10 = A
       r11 = B
       rdi = G
       rsi = C
       rcx = F
       rdx = D
    */
    movq    %rax, %r10              /* A */
    movq    %rdx, %r11              /* B */
    movq    %rcx, %rcx              /* F */
    movq    %rsi, %rsi              /* C */
    movq    %rdi, %rdx              /* D */
    movq    %r8,  %rdi              /* G */

    /* Now: rbp=ni, r12=nj, r13=nk, r14=nl, r15=nm
            r9=E, r10=A, r11=B, rcx=F, rsi=C, rdx=D, rdi=G */

    /* ------------------------------------------------------------ */
    /* 1. E = A * B : ni x nk * nk x nj -> ni x nj */
    /* p=ni(rbp), r=nk(r13), q=nj(r12) */
    xorl    %ebx, %ebx              /* i = 0 */
.Louter1:
    cmpq    %rbp, %rbx
    jge     .Ldone1

    /* E[i] = E + i*nj */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r9,%rax,8), %r8       /* row = E + i*nj */

    /* zero the row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero1:
    cmpq    %r12, %rax
    jge     .Lzero1_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero1
.Lzero1_tail:
    cmpq    %r12, %rax
    jge     .Lzero1_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero1_tail
.Lzero1_done:

    /* k loop */
    xorl    %ecx, %ecx              /* k = 0 */
.Lk1:
    cmpq    %r13, %rcx
    jge     .Lnext1

    /* broadcast A[i][k] */
    movq    %rbx, %rax
    imulq   %r13, %rax              /* i*nk */
    addq    %rcx, %rax
    vbroadcastsd (%r10,%rax,8), %ymm0

    /* Z row = B + k*nj */
    movq    %rcx, %rax
    imulq   %r12, %rax              /* k*nj */
    leaq    (%r11,%rax,8), %r13     /* Z row */

    /* inner j loop */
    xorl    %eax, %eax              /* j */
.Lj1:
    cmpq    %r12, %rax
    jge     .Lk1_inc
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj1
.Lk1_inc:
    /* scalar tail */
    cmpq    %r12, %rax
    jge     .Lk1_done
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk1_inc
.Lk1_done:
    incq    %rcx
    jmp     .Lk1

.Lnext1:
    incq    %rbx
    jmp     .Louter1
.Ldone1:

    /* ------------------------------------------------------------ */
    /* 2. F = C * D : nj x nm * nm x nl -> nj x nl */
    /* p=nj(r12), r=nm(r15), q=nl(r14) */
    xorl    %ebx, %ebx              /* i = 0 */
.Louter2:
    cmpq    %r12, %rbx
    jge     .Ldone2

    /* F[i] = F + i*nl */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rcx,%rax,8), %r8      /* row = F + i*nl */

    /* zero the row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero2:
    cmpq    %r14, %rax
    jge     .Lzero2_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero2
.Lzero2_tail:
    cmpq    %r14, %rax
    jge     .Lzero2_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero2_tail
.Lzero2_done:

    /* k loop */
    xorl    %edx, %edx              /* k = 0 */
.Lk2:
    cmpq    %r15, %rdx
    jge     .Lnext2

    /* broadcast C[i][k] */
    movq    %rbx, %rax
    imulq   %r15, %rax              /* i*nm */
    addq    %rdx, %rax
    vbroadcastsd (%rsi,%rax,8), %ymm0   /* C is in rsi */

    /* Z row = D + k*nl */
    movq    %rdx, %rax
    imulq   %r14, %rax              /* k*nl */
    leaq    (%rdx,%rax,8), %r15     /* D + k*nl */

    /* inner j loop */
    xorl    %eax, %eax              /* j */
.Lj2:
    cmpq    %r14, %rax
    jge     .Lk2_inc
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj2
.Lk2_inc:
    cmpq    %r14, %rax
    jge     .Lk2_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk2_inc
.Lk2_done:
    incq    %rdx
    jmp     .Lk2

.Lnext2:
    incq    %rbx
    jmp     .Louter2
.Ldone2:

    /* ------------------------------------------------------------ */
    /* 3. G = E * F : ni x nj * nj x nl -> ni x nl */
    /* p=ni(rbp), r=nj(r12), q=nl(r14) */
    /* E=r9, F=rcx, G=rdi */
    xorl    %ebx, %ebx              /* i = 0 */
.Louter3:
    cmpq    %rbp, %rbx
    jge     .Ldone3

    /* G[i] = G + i*nl */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rdi,%rax,8), %r8      /* row = G + i*nl */

    /* zero the row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero3:
    cmpq    %r14, %rax
    jge     .Lzero3_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero3
.Lzero3_tail:
    cmpq    %r14, %rax
    jge     .Lzero3_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero3_tail
.Lzero3_done:

    /* k loop */
    xorl    %edx, %edx              /* k = 0 */
.Lk3:
    cmpq    %r12, %rdx
    jge     .Lnext3

    /* broadcast E[i][k] */
    movq    %rbx, %rax
    imulq   %r12, %rax              /* i*nj */
    addq    %rdx, %rax
    vbroadcastsd (%r9,%rax,8), %ymm0    /* E in r9 */

    /* Z row = F + k*nl */
    movq    %rdx, %rax
    imulq   %r14, %rax              /* k*nl */
    leaq    (%rcx,%rax,8), %r15     /* F + k*nl */

    /* inner j loop */
    xorl    %eax, %eax              /* j */
.Lj3:
    cmpq    %r14, %rax
    jge     .Lk3_inc
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj3
.Lk3_inc:
    cmpq    %r14, %rax
    jge     .Lk3_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk3_inc
.Lk3_done:
    incq    %rdx
    jmp     .Lk3

.Lnext3:
    incq    %rbx
    jmp     .Louter3
.Ldone3:

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
