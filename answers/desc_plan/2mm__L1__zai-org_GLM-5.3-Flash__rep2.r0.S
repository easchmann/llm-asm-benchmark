/* void mm2(long ni, long nj, long nk, long nl,
           double alpha, double beta,
           double *tmp, const double *A, const double *B,
           const double *C, double *D)

Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
Phase 2: D[i][j]  = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
*/
    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15                    /* now: ret at 48(%rsp) */

    movq  %rdi, %rbx              /* ni */
    movq  %rsi, %r12              /* nj */
    movq  %rdx, %rbp              /* nk */
    movq  %rcx, %r10              /* nl (parked until phase 2) */
    movq  %r8,  %r13              /* tmp base */
    movq  %r9,  %r14              /* A base */
    movq  56(%rsp), %r15          /* B base (stack arg) */
    lea   (,%r12,8), %rdx         /* nj*8: B row stride / tmp row stride */
    vbroadcastsd %xmm0, %ymm0     /* alpha broadcast (kept through phase 1) */

/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
    movq  %rbx, %rdi              /* row counter */
    movq  %r13, %rax              /* current tmp row base */
    movq  %r14, %r8               /* current A row base */
.Lrow1:
    movq  %r12, %rcx
    xorl  %r11d, %r11d            /* r11 = byte offset of column block */
    andq  $-16, %rcx              /* columns covered by vector code */
    jz    .Ltail1
.Lblock1:
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    movq  %r15, %r9               /* current B row */
    xorl  %esi, %esi              /* k = 0 */
.Lk1:
    vbroadcastsd (%r8,%rsi,8), %ymm2   /* A[i][k] */
    vmulpd (%r9,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    vmulpd 32(%r9,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4
    vmulpd 64(%r9,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm5, %ymm5
    vmulpd 96(%r9,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    addq  %rdx, %r9               /* next B row */
    incq  %rsi
    cmpq  %rbp, %rsi
    jb    .Lk1
    vmulpd %ymm0, %ymm3, %ymm3    /* scale by alpha */
    vmulpd %ymm0, %ymm4, %ymm4
    vmulpd %ymm0, %ymm5, %ymm5
    vmulpd %ymm0, %ymm6, %ymm6
    vmovupd %ymm3, (%rax,%r11)
    vmovupd %ymm4, 32(%rax,%r11)
    vmovupd %ymm5, 64(%rax,%r11)
    vmovupd %ymm6, 96(%rax,%r11)
    addq  $128, %r11
    subq  $16, %rcx
    jnz   .Lblock1
.Ltail1:
    movq  %r12, %rcx
    andq  $15, %rcx               /* remaining scalar columns */
    jz    .Lnext1
.Lstail1:
    vxorpd %xmm3, %xmm3, %xmm3
    lea   (%r15,%r11), %r9        /* B[k][tailcol] */
    xorl  %esi, %esi
.Lsk1:
    vmovsd (%r8,%rsi,8), %xmm4    /* A[i][k] */
    vmovsd (%r9), %xmm5           /* B[k][tailcol] */
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    addq  %rdx, %r9
    incq  %rsi
    cmpq  %rbp, %rsi
    jb    .Lsk1
    vmulsd %xmm0, %xmm3, %xmm3    /* * alpha */
    vmovsd %xmm3, (%rax,%r11)
    addq  $8, %r11
    decq  %rcx
    jnz   .Lstail1
.Lnext1:
    lea   (%r8,%rbp,8), %r8       /* A row += nk*8 */
    addq  %rdx, %rax              /* tmp row += nj*8 */
    decq  %rdi
    jnz   .Lrow1

/* ---------------- Phase 2: D = beta*D + tmp * C ---------------- */
    movq  64(%rsp), %r14          /* C base */
    movq  72(%rsp), %r15          /* D base */
    movq  %r10, %r9
    shlq  $3, %r9                 /* nl*8: C row stride / D row stride */
    vbroadcastsd %xmm1, %ymm1     /* beta broadcast */
    movq  %rbx, %rdi              /* row counter */
    movq  %r13, %rax              /* current tmp row base */
    movq  %r15, %r8               /* current D row base */
.Lrow2:
    movq  %r9, %rcx
    shrq  $3, %rcx                /* nl */
    xorl  %r11d, %r11d            /* r11 = byte offset of column block */
    andq  $-16, %rcx
    jz    .Ltail2
.Lblock2:
    vmovupd (%r8,%r11), %ymm3     /* load old D, scale by beta */
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd 32(%r8,%r11), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4
    vmovupd 64(%r8,%r11), %ymm5
    vmulpd %ymm1, %ymm5, %ymm5
    vmovupd 96(%r8,%r11), %ymm6
    vmulpd %ymm1, %ymm6, %ymm6
    movq  %r14, %r10              /* current C row */
    xorl  %esi, %esi              /* k = 0 */
.Lk2:
    vbroadcastsd (%rax,%rsi,8), %ymm2  /* tmp[i][k] */
    vmulpd (%r10,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    vmulpd 32(%r10,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4
    vmulpd 64(%r10,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm5, %ymm5
    vmulpd 96(%r10,%r11), %ymm2, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    addq  %r9, %r10               /* next C row */
    incq  %rsi
    cmpq  %r12, %rsi
    jb    .Lk2
    vmovupd %ymm3, (%r8,%r11)
    vmovupd %ymm4, 32(%r8,%r11)
    vmovupd %ymm5, 64(%r8,%r11)
    vmovupd %ymm6, 96(%r8,%r11)
    addq  $128, %r11
    subq  $16, %rcx
    jnz   .Lblock2
.Ltail2:
    movq  %r9, %rcx
    shrq  $3, %rcx                /* nl */
    andq  $15, %rcx               /* remaining scalar columns */
    jz    .Lnext2
.Lstail2:
    vmovsd (%r8,%r11), %xmm3      /* beta * old D[i][tailcol] */
    vmulsd %xmm1, %xmm3, %xmm3
    lea   (%r14,%r11), %r10       /* C[k][tailcol] */
    xorl  %esi, %esi
.Lsk2:
    vmovsd (%rax,%rsi,8), %xmm4   /* tmp[i][k] */
    vmovsd (%r10), %xmm5          /* C[k][tailcol] */
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    addq  %r9, %r10
    incq  %rsi
    cmpq  %r12, %rsi
    jb    .Lsk2
    vmovsd %xmm3, (%r8,%r11)
    addq  $8, %r11
    decq  %rcx
    jnz   .Lstail2
.Lnext2:
    addq  %rdx, %rax              /* tmp row += nj*8 */
    addq  %r9, %r8                /* D row += nl*8 */
    decq  %rdi
    jnz   .Lrow2

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size mm2, .-mm2
