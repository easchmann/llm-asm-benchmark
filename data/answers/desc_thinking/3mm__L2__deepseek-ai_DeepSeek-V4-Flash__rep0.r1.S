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

    /* Save arguments in callee-saved registers */
    mov    %rdi, %r12        /* ni */
    mov    %rsi, %r13        /* nj */
    mov    %rdx, %r14        /* nk */
    mov    %rcx, %r15        /* nl */
    mov    %r8,  %rbp        /* nm */
    mov    %r9,  %rbx        /* E */

    /* Load pointer arguments from stack */
    mov    56(%rsp), %rax    /* A */
    mov    %rax, 0(%rsp)
    mov    64(%rsp), %rax    /* B */
    mov    %rax, 8(%rsp)
    mov    72(%rsp), %rax    /* F */
    mov    %rax, 16(%rsp)
    mov    80(%rsp), %rax    /* C */
    mov    %rax, 24(%rsp)
    mov    88(%rsp), %rax    /* D */
    mov    %rax, 32(%rsp)
    mov    96(%rsp), %rax    /* G */
    mov    %rax, 40(%rsp)

    /* ------------------------------------------------------------
       Step 1: Compute E = A * B   (ni x nj)
       matmul_double(rows=ni, cols=nj, K=nk, C=E, A=A, B=B)
       ------------------------------------------------------------ */
    mov    %r12, %rdi        /* rows = ni */
    mov    %r13, %rsi        /* cols = nj */
    mov    %r14, %rdx        /* K = nk */
    mov    %rbx, %rcx        /* C = E */
    mov    0(%rsp), %r8      /* A */
    mov    8(%rsp), %r9      /* B */
    call   matmul_double

    /* ------------------------------------------------------------
       Step 2: Compute F = C * D   (nj x nl)
       matmul_double(rows=nj, cols=nl, K=nm, C=F, A=C, B=D)
       ------------------------------------------------------------ */
    mov    %r13, %rdi        /* rows = nj */
    mov    %r15, %rsi        /* cols = nl */
    mov    %rbp, %rdx        /* K = nm */
    mov    16(%rsp), %rcx    /* C = F */
    mov    24(%rsp), %r8     /* A = C */
    mov    32(%rsp), %r9     /* B = D */
    call   matmul_double

    /* ------------------------------------------------------------
       Step 3: Compute G = E * F   (ni x nl)
       matmul_double(rows=ni, cols=nl, K=nj, C=G, A=E, B=F)
       ------------------------------------------------------------ */
    mov    %r12, %rdi        /* rows = ni */
    mov    %r15, %rsi        /* cols = nl */
    mov    %r13, %rdx        /* K = nj */
    mov    40(%rsp), %rcx    /* C = G */
    mov    %rbx, %r8         /* A = E */
    mov    16(%rsp), %r9     /* B = F */
    call   matmul_double

    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

/* --------------------------------------------------------------
   matmul_double:  
   void matmul_double(long rows, long cols, long K,
                      double *C, const double *A, const double *B)
   C = A * B (row-major)
   Args: rdi=rows, rsi=cols, rdx=K, rcx=C, r8=A, r9=B
   -------------------------------------------------------------- */
matmul_double:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    mov    %rdi, %r12        /* rows */
    mov    %rsi, %r13        /* cols */
    mov    %rdx, %r14        /* K */
    mov    %rcx, %r15        /* C */
    mov    %r8,  %rbx        /* A */
    mov    %r9,  %rbp        /* B */

    /* Compute strides in elements:
       A row stride = K
       B row stride = cols
       C row stride = cols */
    mov    %r14, %rax        /* A_row_step = K */
    mov    %r13, %rdx        /* B_row_step = cols, C_row_step = cols */

    /* Loop i over rows */
    xor    %r8, %r8          /* i = 0 */
L_rows:
    cmp    %r12, %r8
    jge    L_done

    /* Loop j over cols */
    xor    %r9, %r9          /* j = 0 */
L_cols:
    cmp    %r13, %r9
    jge    L_next_row

    /* Compute C[i][j] = sum_{k=0}^{K-1} A[i*K+k] * B[k*cols+j] */
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %r10, %r10        /* k = 0 */

    /* Address of A[i][0] */
    mov    %r8, %rax
    imul   %r14, %rax        /* i*K */
    lea    (%rbx,%rax,8), %rdi   /* &A[i][0] */

    /* Address of B[0][j] */
    mov    %r9, %rax
    lea    (%rbp,%rax,8), %rsi   /* &B[0][j] */

L_k:
    cmp    %r14, %r10
    jge    L_k_done

    /* Load 4 doubles from A[i][k] */
    vmovupd (%rdi,%r10,8), %ymm1
    /* Load 4 doubles from B[k][j] with stride cols */
    mov    %r10, %rax
    imul   %r13, %rax        /* k*cols */
    add    %r9, %rax         /* k*cols + j */
    lea    (%rbp,%rax,8), %rcx   /* &B[k][j] */
    vmovupd (%rcx), %ymm2

    vfmadd231pd %ymm2, %ymm1, %ymm0
    add    $4, %r10
    jmp    L_k

L_k_done:
    /* Horizontal sum ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* Store result */
    mov    %r8, %rax
    imul   %r13, %rax        /* i*cols */
    add    %r9, %rax         /* i*cols + j */
    vmovsd %xmm0, (%r15,%rax,8)

    inc    %r9
    jmp    L_cols

L_next_row:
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
