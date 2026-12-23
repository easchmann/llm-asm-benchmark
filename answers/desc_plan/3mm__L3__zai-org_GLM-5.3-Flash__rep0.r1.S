/* mm3 — G = (A*B) * (C*D), using E and F as scratch.
 *
 * Phase 1: E = A*B        (ni x nj, inner nk)
 * Phase 2: F = C*D        (nj x nl, inner nm)
 * Phase 3: G = E*F        (ni x nl, inner nj)
 *
 * Each phase accumulates outer-product style: for every output row,
 * zero the row, then for each k broadcast the scalar and multiply-add
 * a contiguous row of the other operand into the output row in memory.
 * All inner accesses are unit stride (AVX/AVX2, 4 doubles per ymm).
 *
 * Note: INNERROW advances both r8 and r11 by exactly 8*len bytes, so
 * after the inner loop r8 already points at the next row of the
 * streamed operand — no extra row-advance add is performed.
 */

    .text
    .globl mm3
    .type mm3, @function

/* Zero `len` doubles starting at current row base r11 (r11 untouched;
 * uses r9, rax as scratch; ymm3/xmm4 must be zero). */
.macro ZEROROW len
    movq    %r11, %r9
    movq    \len, %rax
    shrq    $2, %rax
    jz      101f
100:
    vmovupd %ymm3, (%r9)
    addq    $32, %r9
    decq    %rax
    jnz     100b
101:
    movq    \len, %rax
    andq    $3, %rax
    jz      103f
102:
    vmovsd  %xmm4, (%r9)
    addq    $8, %r9
    decq    %rax
    jnz     102b
103:
.endm

/* Accumulate broadcast ymm0 * row at r8 into row at r11, length `len`
 * doubles; r8 and r11 each advance exactly 8*len bytes. */
.macro INNERROW len
    movq    \len, %r9
    shrq    $2, %r9
    jz      111f
110:
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq    $32, %r8
    addq    $32, %r11
    decq    %r9
    jnz     110b
111:
    movq    \len, %r9
    andq    $3, %r9
    jz      113f
112:
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
    addq    $8, %r8
    addq    $8, %r11
    decq    %r9
    jnz     112b
113:
.endm

mm3:
    /* Args: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
       stack: A=+64 B=+72 F=+80 C=+88 D=+96 G=+104 (after prologue) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %rbx          /* rbx = ni */
    movq    %rsi, %r12          /* r12 = nj */
    movq    %rdx, %r13          /* r13 = nk */
    movq    %rcx, %r14          /* r14 = nl */
    movq    %r8,  %r15          /* r15 = nm */
    movq    %r9,  (%rsp)        /* save E pointer */

    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4

/* ---------------- Phase 1: E = A * B ---------------- */
    movq    %rbx, %rdi          /* outer countdown: ni rows */
    movq    64(%rsp), %r10      /* r10 = A element pointer */
    movq    (%rsp), %r11        /* r11 = E row base */
    movq    72(%rsp), %rsi      /* rsi = B base */
.Lp1outer:
    ZEROROW %r12                /* zero E row (nj doubles) */
    movq    %r11, %rdx          /* rdx = E row base */
    movq    %rsi, %r8           /* r8 = B row pointer for k=0 */
    movq    %r13, %rcx
    testq   %rcx, %rcx
    jz      .Lp1midend
.Lp1mid:
    vbroadcastsd (%r10), %ymm0  /* A[i,k] */
    addq    $8, %r10
    movq    %rdx, %r11          /* restart at E row base */
    INNERROW %r12               /* += A[i,k]*B[k,:] over nj elems;
                                   r8 now at next B row, r11 advanced
                                   one full E row */
    decq    %rcx
    jnz     .Lp1mid
.Lp1midend:
    /* r11 advanced one full E row (8*nj) in the last middle pass */
    decq    %rdi
    jnz     .Lp1outer

/* ---------------- Phase 2: F = C * D ---------------- */
    movq    %r12, %rdi          /* outer countdown: nj rows */
    movq    88(%rsp), %r10      /* r10 = C element pointer (row-major
                                   traversal is globally contiguous) */
    movq    80(%rsp), %r11      /* r11 = F row base */
    movq    96(%rsp), %rsi      /* rsi = D base */
.Lp2outer:
    ZEROROW %r14                /* zero F row (nl doubles) */
    movq    %r11, %rdx          /* rdx = F row base */
    movq    %rsi, %r8           /* r8 = D row pointer for m=0 */
    movq    %r15, %rcx
    testq   %rcx, %rcx
    jz      .Lp2midend
.Lp2mid:
    vbroadcastsd (%r10), %ymm0  /* C[j,m] */
    addq    $8, %r10
    movq    %rdx, %r11          /* restart at F row base */
    INNERROW %r14               /* += C[j,m]*D[m,:] over nl elems;
                                   r8 now at next D row */
    decq    %rcx
    jnz     .Lp2mid
.Lp2midend:
    decq    %rdi
    jnz     .Lp2outer

/* ---------------- Phase 3: G = E * F ---------------- */
    movq    %rbx, %rdi          /* outer countdown: ni rows */
    movq    (%rsp), %r10        /* r10 = E element pointer (contiguous) */
    movq    104(%rsp), %r11     /* r11 = G row base */
    movq    80(%rsp), %rsi      /* rsi = F base */
.Lp3outer:
    ZEROROW %r14                /* zero G row (nl doubles) */
    movq    %r11, %rdx          /* rdx = G row base */
    movq    %rsi, %r8           /* r8 = F row pointer for j=0 */
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      .Lp3midend
.Lp3mid:
    vbroadcastsd (%r10), %ymm0  /* E[i,j] */
    addq    $8, %r10
    movq    %rdx, %r11          /* restart at G row base */
    INNERROW %r14               /* += E[i,j]*F[j,:] over nl elems;
                                   r8 now at next F row */
    decq    %rcx
    jnz     .Lp3mid
.Lp3midend:
    decq    %rdi
    jnz     .Lp3outer

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
