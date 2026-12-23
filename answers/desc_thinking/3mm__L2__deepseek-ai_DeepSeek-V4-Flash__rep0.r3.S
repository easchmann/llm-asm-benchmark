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
    # push callee-saved registers
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $56, %rsp

    # Save arguments in callee-saved registers
    mov    %rdi, %r12        /* ni */
    mov    %rsi, %r13        /* nj */
    mov    %rdx, %r14        /* nk */
    mov    %rcx, %r15        /* nl */
    mov    %r8,  %rbp        /* nm */
    mov    %r9,  %rbx        /* E */

    # Load pointers from stack
    # Stack after pushes: original_rsp - 48 - 56 = original_rsp - 104
    # 7th arg (A) at original_rsp+8  => %rsp + 112
    # 8th arg (B) at original_rsp+16 => %rsp + 120
    # 9th arg (F) at original_rsp+24 => %rsp + 128
    # 10th arg (C) at original_rsp+32 => %rsp + 136
    # 11th arg (D) at original_rsp+40 => %rsp + 144
    # 12th arg (G) at original_rsp+48 => %rsp + 152
    
    mov    112(%rsp), %rax   /* A */
    mov    %rax, 0(%rsp)
    mov    120(%rsp), %rax   /* B */
    mov    %rax, 8(%rsp)
    mov    128(%rsp), %rax   /* F */
    mov    %rax, 16(%rsp)
    mov    136(%rsp), %rax   /* C */
    mov    %rax, 24(%rsp)
    mov    144(%rsp), %rax   /* D */
    mov    %rax, 32(%rsp)
    mov    152(%rsp), %rax   /* G */
    mov    %rax, 40(%rsp)

    /* Step 1: E = A * B  (ni x nj) */
    mov    %r12, %rdi        /* rows = ni */
    mov    %r13, %rsi        /* cols = nj */
    mov    %r14, %rdx        /* K = nk */
    mov    %rbx, %rcx        /* C = E */
    mov    0(%rsp), %r8      /* A */
    mov    8(%rsp), %r9      /* B */
    call   matmul_double

    /* Step 2: F = C * D  (nj x nl) */
    mov    %r13, %rdi        /* rows = nj */
    mov    %r15, %rsi        /* cols = nl */
    mov    %rbp, %rdx        /* K = nm */
    mov    16(%rsp), %rcx    /* C = F */
    mov    24(%rsp), %r8     /* A = C */
    mov    32(%rsp), %r9     /* B = D */
    call   matmul_double

    /* Step 3: G = E * F  (ni x nl) */
    mov    %r12, %rdi        /* rows = ni */
    mov    %r15, %rsi        /* cols = nl */
    mov    %r13, %rdx        /* K = nj */
    mov    40(%rsp), %rcx    /* C = G */
    mov    %rbx, %r8         /* A = E */
    mov    16(%rsp), %r9     /* B = F */
    call   matmul_double

    add    $56, %rsp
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
   C = A * B  (row-major)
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

    xor    %r8, %r8          /* i = 0 */
.L_rows:
    cmp    %r12, %r8
    jge    .L_done

    xor    %r9, %r9          /* j = 0 */
.L_cols:
    cmp    %r13, %r9
    jge    .L_next_row

    /* Compute C[i][j] = sum_{k=0}^{K-1} A[i*K+k] * B[k*cols+j] */
    vxorpd %xmm0, %xmm0, %xmm0
    xor    %r10, %r10        /* k = 0 */

    /* &A[i][0] */
    mov    %r8, %rax
    imul   %r14, %rax
    lea    (%rbx,%rax,8), %rdi

    /* &B[0][j] */
    mov    %r9, %rax
    lea    (%rbp,%rax,8), %rsi

.L_k:
    cmp    %r14, %r10
    jge    .L_k_done

    vmovsd (%rdi,%r10,8), %xmm1
    mov    %r10, %rax
    imul   %r13, %rax
    add    %r9, %rax
    vmovsd (%rbp,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    inc    %r10
    jmp    .L_k

.L_k_done:
    /* store C[i][j] */
    mov    %r8, %rax
    imul   %r13, %rax
    add    %r9, %rax
    vmovsd %xmm0, (%r15,%rax,8)

    inc    %r9
    jmp    .L_cols

.L_next_row:
    inc    %r8
    jmp    .L_rows

.L_done:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm3, .-mm3
