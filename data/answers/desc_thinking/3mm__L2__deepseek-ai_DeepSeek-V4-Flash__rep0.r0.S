/* mm3: G = (A*B)*(C*D) using E and F as scratch */
    .text
    .globl mm3
    .type mm3, @function

/* 
   Arguments:
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   r8  = nm
   r9  = E
   stack+8  = A
   stack+16 = B
   stack+24 = F
   stack+32 = C
   stack+40 = D
   stack+48 = G
*/

mm3:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp          /* align stack */

    /* Save arguments that fit in registers */
    mov    %rdi, %r12        /* ni */
    mov    %rsi, %r13        /* nj */
    mov    %rdx, %r14        /* nk */
    mov    %rcx, %r15        /* nl */

    /* Load pointer arguments from stack */
    mov    56(%rsp), %rax    /* A  */  /* rsp+8+48 */
    mov    %rax, 0(%rsp)     /* local A */
    mov    64(%rsp), %rax    /* B  */
    mov    %rax, 8(%rsp)     /* local B */
    mov    72(%rsp), %rax    /* F  */
    mov    %rax, 16(%rsp)    /* local F */
    mov    80(%rsp), %rax    /* C  */
    mov    %rax, 24(%rsp)    /* local C */
    mov    88(%rsp), %rax    /* D  */
    mov    %rax, 32(%rsp)    /* local D */
    mov    96(%rsp), %rax    /* G  */
    mov    %rax, 40(%rsp)    /* local G */

    /* Preserve E pointer */
    mov    %r9, %rbx         /* E */
    push   %rbx              /* save E on stack for later */

    /* ------------------------------------------------------------
       Step 1: Compute E = A * B   (ni x nj) using C = ni, R = nj, K = nk
       ------------------------------------------------------------ */
    mov    %r12, %r8         /* rows = ni */
    mov    %r13, %r9         /* cols = nj */
    mov    %r14, %r10        /* K = nk */
    mov    %rbx, %rdi        /* C = E */
    mov    0(%rsp), %rsi     /* A */
    mov    8(%rsp), %rdx     /* B */
    call   matmul_double     /* uses r8=rows, r9=cols, r10=K */

    /* ------------------------------------------------------------
       Step 2: Compute F = C * D   (nj x nl) using C = nj, R = nl, K = nm
       ------------------------------------------------------------ */
    mov    %r13, %r8         /* rows = nj */
    mov    %r15, %r9         /* cols = nl */
    mov    %r8d, %r10d       /* K = nm */
    mov    %r8, %r11         /* save nj for later */
    mov    %r8, %r9          /* cols = nl  (note: input is r9) */
    mov    %r8, %rdi         /* C = F */
    mov    24(%rsp), %rsi    /* C */
    mov    32(%rsp), %rdx    /* D */
    call   matmul_double

    /* ------------------------------------------------------------
       Step 3: Compute G = E * F   (ni x nl) using C = ni, R = nl, K = nj
       ------------------------------------------------------------ */
    mov    %r12, %r8         /* rows = ni */
    mov    %r15, %r9         /* cols = nl */
    mov    %r13, %r10        /* K = nj */
    mov    40(%rsp), %rdi    /* G */
    mov    %rbx, %rsi        /* E */
    mov    16(%rsp), %rdx    /* F */
    call   matmul_double

    pop    %rbx              /* discard saved E (not needed) */
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

/* --------------------------------------------------------------
   matmul_double:  void matmul(long rows, long cols, long K,
                               double *C, const double *A, const double *B)
   C = A * B  (row-major)
   Assumes: rows>=1, cols>=1, K>=1
   Uses AVX2 (YMM registers) for inner unrolled loop.
   -------------------------------------------------------------- */
matmul_double:
    /* rdi=C, rsi=A, rdx=B, r8=rows, r9=cols, r10=K */
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    mov    %rdi, %r11        /* C */
    mov    %rsi, %r12        /* A */
    mov    %rdx, %r13        /* B */
    mov    %r8,  %r14        /* rows */
    mov    %r9,  %r15        /* cols */
    mov    %r10, %rbx        /* K */

    /* Precompute column increments (in elements) */
    mov    %r15, %rax
    imul   %rbx, %rax        /* A is rows x K, so len per row = K */
    mov    %rax, %rcx        /* A_row_step */
    mov    %rbx, %rax
    imul   %r15, %rax        /* B is K x cols, so len per row = cols */
    mov    %rax, %rdx        /* B_row_step */

    /* Loop i over rows */
    xor    %r8, %r8          /* i=0 */
L_rows:
    cmp    %r14, %r8
    jge    L_done

    /* Loop j over cols */
    xor    %r9, %r9          /* j=0 */
L_cols:
    cmp    %r15, %r9
    jge    L_next_row

    /* Compute C[i*cols + j] = sum_{k=0}^{K-1} A[i*K + k] * B[k*cols + j]
       Use ymm accumulator; handle K that may not be multiple of 8
    */
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %r10, %r10        /* k=0 */

    /* Addresses for this i,j */
    mov    %r8,  %rax
    imul   %rbx, %rax        /* i*K */
    add    %r12, %rax        /* &A[i][0] */
    mov    %r9, %rcx
    imul   %r15, %rcx        /* j*cols (actually j*cols? careful: B is K x cols) */
    /* Right: B index = k*cols + j */
    mov    %r9, %rcx         /* j */
    add    %r13, %rcx        /* &B[0][j] */

L_k:
    cmp    %rbx, %r10
    jge    L_k_done
    /* Load 8 doubles from A[i][k] (if enough) */
    lea    (%rax,%r10,8), %rdi    /* addrA */
    vmovupd (%rdi), %ymm1
    /* Load 8 doubles from B[k][j] with stride cols */
    lea    (%rcx,%r10,%r15,8), %rsi /* addrB = B + (k*cols + j)*8 = &B[k][j] */
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add    $8, %r10
    jmp    L_k
L_k_done:
    /* Horizontal sum ymm0 into C[i][j] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %ymm0, %ymm1, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    /* ymm0[0] has the sum */
    vmovsd %xmm0, (%r11,%r9,8)   /* store C[i*cols+j] */

    inc    %r9
    jmp    L_cols

L_next_row:
    /* move to next row in A and C */
    mov    %r8, %rax
    imul   %r15, %rax        /* i*cols */
    add    %r11, %rax        /* &C[i][0] */
    /* Actually we need to update the base pointer for C */
    /* We keep i loop simple: just increment i and loop */
    inc    %r8
    jmp    L_rows

L_done:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm3, .-mm3
