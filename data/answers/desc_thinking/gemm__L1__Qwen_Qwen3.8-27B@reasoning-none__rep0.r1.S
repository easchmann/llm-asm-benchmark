    .globl gemm
    .type gemm, @function

/*
void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)

System V:
  rdi = ni, rsi = nj, rdx = nk, r8 = alpha, r9 = beta, r10 = C, r11 = A, [rsp+8] = B

Row-major: A(ni,nk), B(nk,nj), C(ni,nj)
*/

    /* Save callee-saved */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Setup:
       r12 = C
       r13 = A
       r14 = B
       r15 = ni
       rbx = nj
       r10 = nk  (caller-saved, we can use it; but let's save to be safe? 
             Actually we need nk for k loop. Let me use r10=nk, it's fine since 
             we control its usage. But r10 is caller-saved, we can modify it.)
       xmm0: alpha as double (loaded via movq into xmm0)
       xmm1: beta  as double
       rax = i
       rcx = k
       r9  = j
       r8  = temp pointer
    */

    mov     %r10, %r12          /* r12 = C */
    mov     %r11, %r13          /* r13 = A */
    mov     %rdx, %r10          /* r10 = nk */

    /* Load B from stack (8th arg, at [rsp+8]) */
    mov     8(%rsp), %r14       /* r14 = B */

    mov     %rdi, %r15          /* r15 = ni */
    mov     %rsi, %rbx          /* rbx = nj */

    /* Load alpha and beta */
    movq    %r8, %xmm0          /* xmm0 lower 64b = alpha */
    movq    %r9, %xmm1          /* xmm1 lower 64b = beta */

    /* i loop */
    xor     %rax, %rax

.Lrow_loop:
    cmp     %r15, %rax
    jge     .Lend_row_loop

    /* Scale C[i][*] by beta */
    /* C[i][0] = C + i * nj */
    mov     %rax, %r8
    imul    %rbx, %r8           /* r8 = i * nj */
    lea     (%r12, %r8, 8), %r8 /* r8 = &C[i][0] */

    xor     %r9, %r9            /* r9 = j (in doubles, step 2) */

.Lbeta_loop:
    cmp     %rbx, %r9
    jge     .Ldone_beta
    movapd  (%r8, %r9, 8), %xmm2
    mulpd   %xmm1, %xmm2
    movapd  %xmm2, (%r8, %r9, 8)
    addq    $2, %r9
    jmp     .Lbeta_loop

.Ldone_beta:

    /* k loop */
    xor     %rcx, %rcx          /* rcx = k */

.Lk_loop:
    cmp     %r10, %rcx
    jge     .Lnext_row

    /* Compute A[i][k] = A[i*nk + k] */
    mov     %rax, %r8
    imul    %r10, %r8           /* r8 = i * nk */
    addq    %rcx, %r8           /* r8 = i*nk + k */
    movsd   (%r13, %r8, 8), %xmm2  /* xmm2 = A[i][k] (only lower 64 bits meaningful) */
    
    /* We need to broadcast A[i][k] to both lanes. 
       Load A[i][k] as a scalar, then duplicate it. */
    /* xmm2 has A[i][k] in lower 64 bits. Duplicate: */
    movsd   %xmm2, %xmm3        /* doesn't help; let's use movhpd or shuffle */
    /* Actually, load A[i][k] into xmm2, then use unpackhpd? No.
       Simplest: load into memory or use: 
       movsd to get lower, then dup. Let me use:
       pshufd won't work on 128-bit float nicely for this.
       Use: movhpd %xmm2, %xmm3? No.
       
       Alternative: load A[i][k] twice, or use:
       movsd (%r13,%r8,8), %xmm2   // lower 64 = A[i][k], upper = garbage
       movhpd $0xFFFF, %xmm3        // no
       
       Better: 
       movsd to load into xmm2, then:
       movapd %xmm2, %xmm3
       unpcklpd %xmm2, %xmm3  // unpack low: [A, A]
       So: 
    */
    movapd  %xmm2, %xmm3
    unpcklpd %xmm2, %xmm3      /* xmm3 = [A[i][k], A[i][k]] */

    /* Multiply by alpha: alpha * A[i][k] for both lanes */
    mulpd   %xmm0, %xmm3       /* xmm3 = [alpha*A[i][k], alpha*A[i][k]] */

    /* B[k][j] pointer: B + k * nj */
    mov     %rcx, %r8
    imul    %rbx, %r8           /* r8 = k * nj */
    lea     (%r14, %r8, 8), %r8 /* r8 = &B[k][0] */

    /* j loop: j = 0, 2, 4, ... < nj */
    xor     %r9, %r9            /* r9 = j */

.Lj_loop:
    cmp     %rbx, %r9
    jge     .Ldone_j

    /* Load B[k][j], B[k][j+1] */
    movapd  (%r8, %r9, 8), %xmm4   /* xmm4 = [B[k][j], B[k][j+1]] */

    /* Compute alpha * A[i][k] * B[k][j..j+1] */
    mulpd   %xmm3, %xmm4           /* xmm4 = [alpha*A[i][k]*B[k][j], ...] */

    /* Load C[i][j], C[i][j+1] */
    /* C[i][0] is at r12 + i*nj*8. We need C[i][j] = C[i][0] + j*8 */
    /* We can reuse the r8 from beta scaling? No, r8 was overwritten. */
    /* Recompute: C[i][j] = C + i*nj + j */
    mov     %rax, %r8
    imul    %rbx, %r8              /* r8 = i * nj */
    addq    %r9, %r8               /* r8 = i*nj + j */
    lea     (%r12, %r8, 8), %r8    /* r8 = &C[i][j] */

    movapd  (%r8), %xmm5           /* xmm5 = [C[i][j], C[i][j+1]] */
    addpd   %xmm4, %xmm5           /* xmm5 += alpha*A[i][k]*B[k][j..] */
    movapd  %xmm5, (%r8)           /* store back */

    addq    $2, %r9
    jmp     .Lj_loop

.Ldone_j:
    incq    %rcx
    jmp     .Lk_loop

.Lnext_row:
    incq    %rax
    jmp     .Lrow_loop

.Lend_row_loop:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx

    ret

    .size gemm, .-gemm
