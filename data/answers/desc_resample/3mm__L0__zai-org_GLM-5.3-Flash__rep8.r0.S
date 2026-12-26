/* mm3.S — G = (A*B) * (C*D) with E and F as temporaries.
 *
 * E = A (ni x nk) times B (nk x nj)      -> E (ni x nj)
 * F = C (nj x nm) times D (nm x nl)      -> F (nj x nl)
 * G = E (ni x nj) times F (nj x nl)      -> G (ni x nl)
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX (unaligned 4-double vector operations) with scalar tails;
 * no FMA/AVX-512 required.
 *
 * Stack argument layout on entry:
 *   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *   8(%rsp)=A  16(%rsp)=B  24(%rsp)=F  32(%rsp)=C  40(%rsp)=D  48(%rsp)=G
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * MATMUL MREG, NREG, KREG, OUTSRC, XSRC, YSRC
 *
 * Computes  OUT[m*n] = X (m x k) * Y (k x n), row major, accumulating in
 * memory exactly like the reference triple loop (same summation order).
 *
 * Kernels: for each output row i: zero it, then for each k broadcast
 * X[i*k + k'] ... (X element A[i][k]) and do an axpy over the row with
 * vectorized (4 doubles) main part and scalar tail.
 *
 * Register usage inside the macro:
 *   rax = n, rdx = k, r11 = i counter, r12 = current out row base,
 *   r13 = marching X element pointer, r14 = marching Y row pointer,
 *   r15 = k counter, r10/rcx = temporaries,
 *   ymm0 = broadcast alpha, ymm1 = acc, ymm2 = zero (for clearing),
 *   ymm3 = product temp.
 * The macro preserves rsi, rdi, r8, r9 and the stack frame.
 */
.macro  MATMUL  MREG, NREG, KREG, OUTSRC, XSRC, YSRC
    movq    \NREG, %rax                 /* n */
    movq    \KREG, %rdx                 /* k */
    movq    \MREG, %r11                 /* number of rows to produce */
    movq    \OUTSRC, %r12               /* base of current output row */
    movq    \XSRC, %r13                 /* base of current X row */
    vxorpd  %ymm2, %ymm2, %ymm2         /* zero vector for clearing */

.L\@_iloop:
    movq    \YSRC, %r14                 /* restart march through Y */

    /* ---- zero the current output row (n doubles) ---- */
    movq    %rax, %rcx
    shrq    $2, %rcx                    /* n / 4 vector stores */
    je      .L\@_zdone
    movq    %r12, %r10
.L\@_zvec:
    vmovupd %ymm2, (%r10)
    addq    $32, %r10
    decq    %rcx
    jne     .L\@_zvec
.L\@_zdone:
    movq    %rax, %rcx
    andq    $3, %rcx                    /* n % 4 scalar leftovers */
    je      .L\@_ztdone
    movq    %r12, %r10
.L\@_ztail:
    movq    $0, (%r10)
    addq    $8, %r10
    decq    %rcx
    jne     .L\@_ztail
.L\@_ztdone:

    /* ---- out row += X[i][k] * Yrow[k], for k = 0 .. k-1 ---- */
    movq    %rdx, %r15
.L\@_kloop:
    vbroadcastsd (%r13), %ymm0           /* alpha = X[i][k] */

    /* vector body: 4 doubles at a time */
    movq    %rax, %rcx
    shrq    $2, %rcx
    je      .L\@_adone
    movq    %r12, %r10                  /* restart at output row base */
.L\@_avec:
    vmovupd (%r10), %ymm1               /* acc */
    vmulpd  (%r14), %ymm0, %ymm3        /* Yrow * alpha */
    vaddpd  %ymm3, %ymm1, %ymm1         /* acc += product */
    vmovupd %ymm1, (%r10)
    addq    $32, %r10
    addq    $32, %r14
    decq    %rcx
    jne     .L\@_avec
.L\@_adone:

    /* scalar tail: up to 3 doubles */
    movq    %rax, %rcx
    andq    $3, %rcx
    je      .L\@_atdone
.L\@_atail:
    vmovsd  (%r10), %xmm1               /* acc */
    vmulsd  (%r14), %xmm0, %xmm3        /* Yelem * alpha */
    vaddsd  %xmm3, %xmm1, %xmm1         /* acc += product */
    vmovsd  %xmm1, (%r10)
    addq    $8, %r10
    addq    $8, %r14
    decq    %rcx
    jne     .L\@_atail
.L\@_atdone:

    addq    $8, %r13                    /* next X element of this row */
    decq    %r15
    jne     .L\@_kloop

    /* r13 has marched k*8 bytes = exactly to the start of the next X row;
       advance r12 to the next output row (n doubles) */
    leaq    (%r12,%rax,8), %r12
    decq    %r11
    jne     .L\@_iloop
.endm

mm3:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rcx                        /* save nl: rcx is clobbered later */

    /* New stack argument offsets (5 pushes = 40 bytes):
       0(%rsp)=nl  48(%rsp)=A  56(%rsp)=B  64(%rsp)=F
       72(%rsp)=C  80(%rsp)=D  88(%rsp)=G */

    /* E = A * B :  m=ni(rdi) n=nj(rsi) k=nk(rdx) out=E(r9) X=A Y=B */
    MATMUL  %rdi, %rsi, %rdx, %r9, 48(%rsp), 56(%rsp)

    /* F = C * D :  m=nj(rsi) n=nl(stack) k=nm(r8) out=F X=C Y=D */
    MATMUL  %rsi, (%rsp), %r8, 64(%rsp), 72(%rsp), 80(%rsp)

    /* G = E * F :  m=ni(rdi) n=nl(stack) k=nj(rsi) out=G X=E(r9) Y=F */
    MATMUL  %rdi, (%rsp), %rsi, 88(%rsp), %r9, 64(%rsp)

    addq    $8, %rsp                    /* discard saved nl */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size  mm3, .-mm3
