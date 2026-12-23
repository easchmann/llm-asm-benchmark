    .text
    .globl mm2
    .type mm2, @function
mm2:
    /* System V ABI:
         ni=rdi  nj=rsi  nk=rdx  nl=rcx  tmp=r8  A=r9
         alpha=xmm0  beta=xmm1
         B, C, D at 8(%rsp), 16(%rsp), 24(%rsp) on entry.                       */

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    /* six pushes (48 bytes) -> B at 56(%rsp), C at 64(%rsp), D at 72(%rsp) */

    movq 56(%rsp), %r10          /* r10 = B (base) */
    movq 64(%rsp), %r11          /* r11 = C (base) */
    movq 72(%rsp), %r12          /* r12 = D (base) */

    vbroadcastsd %xmm1, %ymm3    /* ymm3 = beta broadcast (phase 2) */

    /* ------------------------------------------------------------------ */
    /* Phase 1:  tmp = alpha * (A * B)                                     */
    /*   tmp row is zeroed first (scratch area), then for k = 0..nk-1      */
    /*   tmp[i][j] += (alpha * A[i][k]) * B[k][j], products in increasing  */
    /*   order of k.                                                       */
    /* ------------------------------------------------------------------ */
    movq %r9, %r14               /* r14 = walk over elements of A */
    movq %rsi, %r9
    andq $-4, %r9                /* r9 = nj & ~3 (vector part length) */
    movq %r8, %r13               /* r13 = walk over rows of tmp */
    movq %rdi, %rbx              /* rbx = rows of tmp left */

.Lp1_row:
    /* zero the current tmp row */
    vxorpd %ymm4, %ymm4, %ymm4
    xorq %rax, %rax
    testq %r9, %r9
    jz .Lp1_ztail
.Lp1_zvec:
    vmovupd %ymm4, (%r13, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp1_zvec
.Lp1_ztail:
    cmpq %rsi, %rax
    jae .Lp1_kinit
.Lp1_zs:
    movq $0, (%r13, %rax, 8)
    incq %rax
    cmpq %rsi, %rax
    jb .Lp1_zs

.Lp1_kinit:
    movq %r10, %r15              /* r15 = walk over rows of B */
    xorq %rbp, %rbp              /* k = 0 */
.Lp1_k:
    cmpq %rdx, %rbp
    jae .Lp1_rowend

    /* scalar for this k, then broadcast */
    vmulsd (%r14), %xmm0, %xmm2  /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2
    addq $8, %r14                /* next element of the A row */

    /* vector part of the j loop */
    xorq %rax, %rax
    testq %r9, %r9
    jz .Lp1_jtail
.Lp1_jvec:
    vmovupd (%r15, %rax, 8), %ymm4     /* B[k][j..] */
    vmovupd (%r13, %rax, 8), %ymm5     /* tmp[i][j..] */
    vmulpd %ymm2, %ymm4, %ymm4         /* s * B */
    vaddpd %ymm5, %ymm4, %ymm4         /* tmp + s * B */
    vmovupd %ymm4, (%r13, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Lp1_jvec
.Lp1_jtail:
    cmpq %rsi, %rax
    jae .Lp1_jdone
.Lp1_js:
    vmovsd (%r15, %rax, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r13, %rax, 8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13, %rax, 8)
    incq %rax
    cmpq %rsi, %rax
    jb .Lp1_js
.Lp1_jdone:
    addq $8, %r15                /* next row of B */
    incq %rbp
    jmp .Lp1_k

.Lp1_rowend:
    leaq (%r13, %rsi, 8), %r13   /* next row of tmp (stride 8*nj) */
    decq %rbx
    jnz .Lp1_row

    /* ------------------------------------------------------------------ */
    /* Phase 2:  D = beta * D + tmp * C                                    */
    /*   the D row is scaled by beta first, then for j = 0..nj-1           */
    /*   D[i][l] += tmp[i][j] * C[j][l], products in increasing order of j.*/
    /* ------------------------------------------------------------------ */
    movq %rcx, %r10
    andq $-4, %r10               /* r10 = nl & ~3 (vector part length) */
    movq %r8, %r13               /* r13 = walk over rows of tmp */
    movq %r12, %r14              /* r14 = walk over rows of D */
    movq %rdi, %rbx              /* rbx = rows left */

.Lp2_row:
    /* scale D[i][*] by beta */
    xorq %rax, %rax
    testq %r10, %r10
    jz .Lp2_stail
.Lp2_svec:
    vmovupd (%r14, %rax, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax, 8)
    addq $4, %rax
    cmpq %r10, %rax
    jb .Lp2_svec
.Lp2_stail:
    cmpq %rcx, %rax
    jae .Lp2_jinit
.Lp2_ss:
    vmovsd (%r14, %rax, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14, %rax, 8)
    incq %rax
    cmpq %rcx, %rax
    jb .Lp2_ss

.Lp2_jinit:
    movq %r11, %r15              /* r15 = walk over rows of C */
    xorq %rbp, %rbp              /* j = 0 */
.Lp2_j:
    cmpq %rsi, %rbp
    jae .Lp2_rowend

    vbroadcastsd (%r13, %rbp, 8), %ymm2   /* ymm2 = tmp[i][j] broadcast */

    /* vector part of the l loop */
    xorq %rax, %rax
    testq %r10, %r10
    jz .Lp2_ltail
.Lp2_lvec:
    vmovupd (%r15, %rax, 8), %ymm4         /* C[j][l..] */
    vmulpd %ymm2, %ymm4, %ymm4             /* tmp * C */
    vaddpd (%r14, %rax, 8), %ymm4, %ymm4   /* D + tmp * C */
    vmovupd %ymm4, (%r14, %rax, 8)
    addq $4, %rax
    cmpq %r10, %rax
    jb .Lp2_lvec
.Lp2_ltail:
    cmpq %rcx, %rax
    jae .Lp2_ldone
.Lp2_ls:
    vmovsd (%r15, %rax, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r14, %rax, 8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14, %rax, 8)
    incq %rax
    cmpq %rcx, %rax
    jb .Lp2_ls
.Lp2_ldone:
    addq $8, %r15                /* next row of C (stride 8*nl) */
    incq %rbp
    jmp .Lp2_j

.Lp2_rowend:
    leaq (%r13, %rsi, 8), %r13   /* next row of tmp (stride 8*nj) */
    leaq (%r14, %rcx, 8), %r14   /* next row of D  (stride 8*nl) */
    decq %rbx
    jnz .Lp2_row

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
