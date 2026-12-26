/* mm2: tmp = alpha * A * B ; D = beta * D + tmp * C   (row-major, double) */
    .text
    .globl mm2
    .type mm2, @function

/* Register plan:
   callee-saved: rbx=tmp base, rbp=A base, r12=B base, r13=C base,
                 r14=D base, r15=ni
   caller-saved: rdi=row counter, r8=current A/D row ptr, rdx=current tmp row ptr,
                 r9=nj, r10=nk (phase1), r11=nl, rcx=k, rsi/rax=scratch
   xmm0=alpha, xmm1=beta (untouched throughout), xmm2=zero, xmm3/xmm4=scratch
   Stack args (after 6 pushes = 48 bytes + 8 ret): B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
*/
mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov 56(%rsp), %r12          /* B */
    mov 64(%rsp), %r13          /* C */
    mov 72(%rsp), %r14          /* D */
    mov %r8,  %rbx              /* tmp */
    mov %r9,  %rbp              /* A */
    mov %rsi, %r9               /* nj */
    mov %rdx, %r10              /* nk */
    mov %rcx, %r11              /* nl */
    mov %rdi, %r15              /* ni */

    xorpd %xmm2, %xmm2          /* zero constant */

/* ---------------- Phase 1: tmp = alpha * (A * B) ---------------- */
    mov %r15, %rdi              /* row counter i = ni */
    mov %rbp, %r8               /* current A row pointer */
    mov %rbx, %rdx              /* current tmp row pointer */
.Lrow1:
    /* zero the current tmp row (nj doubles) */
    mov %rdx, %rsi
    mov %r9,  %rax
.Lzero:
    movsd %xmm2, (%rsi)
    add $8, %rsi
    sub $1, %rax
    jne .Lzero

    /* k loop (ascending) : tmp row += A[i][k] * B[k][*] */
    xor %rcx, %rcx
.Lk1:
    mov %rcx, %rax
    imul %r9, %rax              /* k * nj */
    lea (%r12,%rax,8), %rsi     /* Brow = B + k*nj */
    movsd (%r8), %xmm3          /* a = A[i][k] */
    add $8, %r8                 /* A elements contiguous along k; after nk steps
                                   r8 lands exactly at next A row start */
    mov %r9, %rax               /* j counter (index = rax-1) */
.Lj1:
    movsd (%rsi,%rax,8), %xmm4  /* B[k][j] */
    mulsd %xmm3, %xmm4          /* a * B[k][j] */
    addsd (%rdx,%rax,8), %xmm4  /* + tmp[i][j] */
    movsd %xmm4, (%rdx,%rax,8)
    sub $1, %rax
    jne .Lj1
    add $1, %rcx
    cmp %r10, %rcx
    jne .Lk1

    /* scale tmp row by alpha */
    mov %r9, %rax
.Lalpha:
    movsd (%rdx,%rax,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%rdx,%rax,8)
    sub $1, %rax
    jne .Lalpha

    /* advance tmp row pointer by nj doubles */
    mov %r9,  %rax
    shl $3,  %rax
    add %rax, %rdx

    sub $1, %rdi
    jne .Lrow1

/* ---------------- Phase 2: D = beta * D + tmp * C ---------------- */
    mov %r15, %rdi              /* row counter i = ni */
    mov %r14, %r8               /* current D row pointer */
    mov %rbx, %rdx              /* current tmp row pointer */
.Lrow2:
    /* scale D row by beta */
    mov %r11, %rax
.Lbeta:
    movsd (%r8,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%r8,%rax,8)
    sub $1, %rax
    jne .Lbeta

    /* k loop (ascending) : D row += tmp[i][k] * C[k][*] */
    xor %rcx, %rcx
.Lk2:
    mov %rcx, %rax
    imul %r11, %rax             /* k * nl */
    lea (%r13,%rax,8), %rsi     /* Crow = C + k*nl */
    movsd (%rdx), %xmm3         /* a = tmp[i][k] */
    add $8, %rdx                /* tmp elements contiguous along k; after nj
                                   steps rdx = row start + nj*8 = start of
                                   next tmp row */
    mov %r11, %rax              /* j counter (index = rax-1) */
.Lj2:
    movsd (%rsi,%rax,8), %xmm4  /* C[k][j] */
    mulsd %xmm3, %xmm4          /* a * C[k][j] */
    addsd (%r8,%rax,8), %xmm4   /* + beta*D[i][j] partial */
    movsd %xmm4, (%r8,%rax,8)
    sub $1, %rax
    jne .Lj2
    add $1, %rcx
    cmp %r9, %rcx
    jne .Lk2

    /* rdx now already points at the start of the next tmp row
       (it advanced exactly nj*8 during the k loop), so no extra
       row advance is needed here. */
    /* advance D row pointer by nl doubles */
    mov %r11, %rax
    shl $3,  %rax
    add %rax, %r8

    sub $1, %rdi
    jne .Lrow2

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
