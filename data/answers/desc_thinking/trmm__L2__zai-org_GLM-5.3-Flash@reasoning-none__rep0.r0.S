/*
 * trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B = alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix (only the strictly lower part,
 * element (k,i) with k > i, is used).  B is an m x n row-major matrix that is
 * overwritten in place.  Both matrices are row major.
 *
 * Per element:
 *   B'[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 * (the diagonal of A is 1 and contributes B[i][j] itself).
 *
 * The rows of B are processed top-down (i = 0 .. m-1); row i only reads B
 * rows k > i, which are still untouched at that point, so all reads see the
 * original input values and the in-place update is valid.
 *
 * Columns are handled in three passes, each sweeping rows i = 0..m-1:
 *   pass 1: blocks of 32 columns (8 x 4-wide AVX accumulators)
 *   pass 2: remaining groups of 4 columns (1 accumulator)
 *   pass 3: leftover 1..3 columns, scalar
 * Since the passes touch disjoint column ranges and never modify rows below
 * the current row, the column ordering does not affect the result.
 *
 * AT&T syntax, System V AMD64 ABI, GNU assembler.
 */
    .text
    .globl  trmm
    .p2align 4
    .type   trmm, @function
trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* args: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */
    mov     %rsi, %rbp
    shl     $3, %rbp                /* rbp = 8*n : B row stride in bytes    */
    mov     %rdi, %r10
    shl     $3, %r10                /* r10 = 8*m : A row stride in bytes    */
    mov     %rsi, %r8
    and     $-4, %r8                /* r8  = nv = n & ~3                    */
    vmovapd %xmm0, %xmm15           /* alpha kept in xmm15 (scalar path)    */
    vbroadcastsd %xmm15, %ymm15     /* ymm15 = alpha broadcast              */

/* ------------------------------------------------------------------ */
/* pass 1 : blocks of 32 columns (8 accumulators, 4-wide)              */
/* ------------------------------------------------------------------ */
    test    %r8, %r8
    je      .Lp1_done
    xor     %ebx, %ebx              /* i = 0 */
.Lp1_i:
    mov     %rbx, %r12
    imul    %rsi, %r12
    lea     (%rcx,%r12,8), %r12     /* r12 = &B[i][0]                       */
    mov     %r8, %rax
    and     $-32, %rax
    shl     $3, %rax
    lea     (%r12,%rax,1), %r15     /* r15 = end of 32-block region         */
    mov     %rbx, %r13
    imul    %rdi, %r13              /* i*m                                  */
    add     %rbx, %r13              /* + i                                  */
    add     %rdi, %r13              /* + m   -> element (i+1)*m + i         */
    lea     (%rdx,%r13,8), %r14     /* r14 = &A[i+1][i] (first A[k][i])     */
    mov     %r12, %r9               /* r9  = block pointer                  */
.Lp1_jtest:
    cmp     %r15, %r9
    jae     .Lp1_nexti
.Lp1_j:
    vmovupd    (%r9), %ymm0
    vmovupd    32(%r9), %ymm1
    vmovupd    64(%r9), %ymm2
    vmovupd    96(%r9), %ymm3
    vmovupd    128(%r9), %ymm4
    vmovupd    160(%r9), %ymm5
    vmovupd    192(%r9), %ymm6
    vmovupd    224(%r9), %ymm7
    mov     %rdi, %rax
    sub     %rbx, %rax
    dec     %rax                    /* rax = k count = m - i - 1            */
    je      .Lp1_store
    lea     (%r9,%rbp,1), %r11      /* r11 = &B[i+1][j]                     */
    mov     %r14, %r13              /* r13 walks column i of A              */
.Lp1_k:
    vbroadcastsd (%r13), %ymm8       /* ymm8 = A[k][i]                       */
    vfmadd231pd (%r11), %ymm8, %ymm0 /* acc += A[k][i] * B[k][j..j+4)       */
    vfmadd231pd 32(%r11), %ymm8, %ymm1
    vfmadd231pd 64(%r11), %ymm8, %ymm2
    vfmadd231pd 96(%r11), %ymm8, %ymm3
    vfmadd231pd 128(%r11), %ymm8, %ymm4
    vfmadd231pd 160(%r11), %ymm8, %ymm5
    vfmadd231pd 192(%r11), %ymm8, %ymm6
    vfmadd231pd 224(%r11), %ymm8, %ymm7
    add     %r10, %r13
    add     %rbp, %r11
    dec     %rax
    jne     .Lp1_k
.Lp1_store:
    vmulpd  %ymm15, %ymm0, %ymm0     /* scale accumulator by alpha           */
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vmovupd %ymm0, (%r9)
    vmovupd %ymm1, 32(%r9)
    vmovupd %ymm2, 64(%r9)
    vmovupd %ymm3, 96(%r9)
    vmovupd %ymm4, 128(%r9)
    vmovupd %ymm5, 160(%r9)
    vmovupd %ymm6, 192(%r9)
    vmovupd %ymm7, 224(%r9)
    add     $256, %r9
    jmp     .Lp1_jtest
.Lp1_nexti:
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp1_i
.Lp1_done:

/* ------------------------------------------------------------------ */
/* pass 2 : remaining groups of 4 columns                              */
/* ------------------------------------------------------------------ */
    testq   $31, %r8
    je      .Lp2_done
    xor     %ebx, %ebx
.Lp2_i:
    mov     %rbx, %r12
    imul    %rsi, %r12
    lea     (%rcx,%r12,8), %r12
    mov     %r8, %rax
    and     $-32, %rax
    shl     $3, %rax
    lea     (%r12,%rax,1), %r9      /* start right after pass-1 region      */
    mov     %r8, %rax
    shl     $3, %rax
    lea     (%r12,%rax,1), %r15     /* end = row base + 8*nv                */
    mov     %rbx, %r13
    imul    %rdi, %r13
    add     %rbx, %r13
    add     %rdi, %r13
    lea     (%rdx,%r13,8), %r14
.Lp2_jtest:
    cmp     %r15, %r9
    jae     .Lp2_nexti
.Lp2_j:
    vmovupd (%r9), %ymm0
    mov     %rdi, %rax
    sub     %rbx, %rax
    dec     %rax
    je      .Lp2_store
    lea     (%r9,%rbp,1), %r11
    mov     %r14, %r13
.Lp2_k:
    vbroadcastsd (%r13), %ymm8
    vfmadd231pd (%r11), %ymm8, %ymm0
    add     %r10, %r13
    add     %rbp, %r11
    dec     %rax
    jne     .Lp2_k
.Lp2_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add     $32, %r9
    jmp     .Lp2_jtest
.Lp2_nexti:
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp2_i
.Lp2_done:

/* ------------------------------------------------------------------ */
/* pass 3 : leftover 1..3 columns, scalar                              */
/* ------------------------------------------------------------------ */
    testq   $3, %rsi
    je      .Lp3_done
    xor     %ebx, %ebx
.Lp3_i:
    mov     %rbx, %r12
    imul    %rsi, %r12
    lea     (%rcx,%r12,8), %r12
    mov     %r8, %rax
    shl     $3, %rax
    lea     (%r12,%rax,1), %r9      /* start at column nv                   */
    lea     (%r12,%rbp,1), %r15     /* end at column n                      */
    mov     %rbx, %r13
    imul    %rdi, %r13
    add     %rbx, %r13
    add     %rdi, %r13
    lea     (%rdx,%r13,8), %r14
.Lp3_jtest:
    cmp     %r15, %r9
    jae     .Lp3_nexti
.Lp3_j:
    vmovsd  (%r9), %xmm1
    mov     %rdi, %rax
    sub     %rbx, %rax
    dec     %rax
    je      .Lp3_store
    lea     (%r9,%rbp,1), %r11
    mov     %r14, %r13
.Lp3_k:
    vmovsd      (%r13), %xmm2
    vfmadd231sd (%r11), %xmm2, %xmm1
    add     %r10, %r13
    add     %rbp, %r11
    dec     %rax
    jne     .Lp3_k
.Lp3_store:
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add     $8, %r9
    jmp     .Lp3_jtest
.Lp3_nexti:
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp3_i
.Lp3_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
