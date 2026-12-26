    .globl gemm
    .type gemm, @function

    /*
    void gemm(long ni, long nj, long nk, double alpha, double beta,
              double *C, const double *A, const double *B)
    
    Registers (System V):
      rdi = ni
      rsi = nj
      rdx = nk
      r8  = alpha (lower 64 bits)
      r9  = beta  (lower 64 bits)
      r10 = C
      r11 = A
      r12 = B
    
    We use:
      - xmm0: alpha
      - xmm1: beta
      - xmm2: A[i][k] broadcast
      - xmm3: temp for loading/storing C
      - xmm4: temp for loading B
      - xmm5: alpha * A[i][k]
      - rax: i loop counter
      - rbx: j loop counter (in elements, multiple of 2)
      - rcx: k loop counter
    */

    /* Save callee-saved registers */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move arguments to appropriate registers */
    mov     %rdi, %r13      /* r13 = ni */
    mov     %rsi, %r14      /* r14 = nj */
    mov     %rdx, %r15      /* r15 = nk */
    movsd   %r8, %xmm0      /* xmm0 = alpha */
    movsd   %r9, %xmm1      /* xmm1 = beta */
    mov     %r10, %rbx      /* rbx = C */
    mov     %r11, %r12      /* r12 = A */
    /* B pointer is in r10 originally, but we saved C to rbx. Let's re-fetch B */
    /* Actually, B was in r10 before we moved it. Let me reorganize. */

    /* Let me redo the register assignments more carefully */
    /* Reload from stack-saved or just use the original values */
    /* The original arguments: rdi=ni, rsi=nj, rdx=nk, r8=alpha, r9=beta, r10=C, r11=A, r12=B (no, B is 8th arg) */
    /* System V: args 1-6 in registers, args 7+ on stack */
    /* arg1: rdi = ni */
    /* arg2: rsi = nj */
    /* arg3: rdx = nk */
    /* arg4: r8  = alpha */
    /* arg5: r9  = beta */
    /* arg6: r10 = C */
    /* arg7: r11 = A */
    /* arg8: r12 = B */

    /* So B is in r12 already. Good. But I overwrote r12 with A. Let me fix. */
    /* I'll restructure: save everything to safe registers first */

    /* Redo: */
    /* The push saved rbx, r12, r13, r14, r15. But r12 was B (input), not callee-saved originally in our usage. */
    /* Actually in System V, r12-r15 are callee-saved, so we must preserve them. */
    /* Let me use different registers for our work. */

    /* Let me restart the logic with clear register usage:
       r13 = ni
       r14 = nj  
       r15 = nk
       xmm0 = alpha
       xmm1 = beta
       rax = i
       rbx = j (offset in elements, step by 2)
       rcx = k
       r12 = C pointer (original arg6)
       r13 was ni... conflict. Let me use:
       rdi -> r13 (ni)
       rsi -> r14 (nj)
       rdx -> r15 (nk)
       r10 -> rax? No, rax is used for i loop.
       
       Let me use:
       r12 = C
       r13 = A  (but A was r11, and r13 was ni... conflict)
       
       OK let me just be explicit:
    */

    /* Clear approach:
       r12 = C pointer
       r13 = A pointer  
       r14 = B pointer
       r15 = ni
       rbx = nj
       r10 = nk  (caller-saved, fine)
       xmm0 = alpha
       xmm1 = beta
       rax = i
       r11 = j (loop var, step 2)
       rcx = k
    */

    mov     %r10, %r12      /* r12 = C */
    mov     %r11, %r13      /* r13 = A */
    mov     %r12, %r14      /* r14 = B (was original r12 = B) */
    mov     %rdi, %r15      /* r15 = ni */
    mov     %rsi, %rbx      /* rbx = nj */
    mov     %rdx, %r10      /* r10 = nk */
    movsd   %r8, %xmm0      /* xmm0 = alpha */
    movsd   %r9, %xmm1      /* xmm1 = beta */

    /* Main loop over rows i */
    xor     %rax, %rax      /* rax = i = 0 */

.Lrow_loop:
    cmp     %r15, %rax
    jae     .Lend_row_loop

    /* For this row i, first multiply C[i][j] by beta for all j */
    mov     %rbx, %r11      /* r11 = j = 0 */
    /* Compute pointer to C[i][0] = C + i * nj */
    mov     %rax, %rcx      /* rcx = i */
    mul     %rbx, %rcx      /* rcx = i * nj */
    lea     (%r12,%rcx,8), %r8   /* r8 = &C[i][0] */

    /* beta * C[i][j] for j = 0, 2, 4, ... */
    xor     %r11, %r11      /* r11 = j = 0 */
.Lbeta_loop:
    mov     %rbx, %r9
    shr     $1, %r9
    cmp     %r11, %r9
    jae     .Ldone_beta
    movapd  (%r8,%r11,8), %xmm3
    mulpd   %xmm1, %xmm3
    movapd  %xmm3, (%r8,%r11,8)
    add     $2, %r11
    jmp     .Lbeta_loop

.Ldone_beta:

    /* Now k loop: for k = 0 to nk-1 */
    xor     %rcx, %rcx      /* rcx = k = 0 */

.Lk_loop:
    cmp     %r10, %rcx
    jae     .Lnext_row

    /* Compute A[i][k] */
    /* A[i][k] = A + i * nk + k */
    mov     %rax, %r9
    mul     %r10, %r9       /* r9 = i * nk */
    add     %rcx, %r9       /* r9 = i * nk + k */
    movsd   (%r13,%r9,8), %xmm2   /* xmm2 = A[i][k] */
    mulpd   %xmm0, %xmm2          /* xmm2 = alpha * A[i][k] */
    movd    %xmm2, %r9
    movd    %r9, %xmm5             /* xmm5 = broadcast of alpha*A[i][k] */

    /* Compute B[k][0] pointer: B + k * nj */
    mov     %rcx, %r9
    mul     %rbx, %r9       /* r9 = k * nj */
    lea     (%r14,%r9,8), %r8   /* r8 = &B[k][0] */

    /* j loop: for j = 0, 2, 4, ... < nj */
    xor     %r11, %r11      /* r11 = j = 0 */

.Lj_loop:
    mov     %rbx, %r9
    shr     $1, %r9
    cmp     %r11, %r9
    jae     .Ldone_j

    /* Load B[k][j] and B[k][j+1] */
    movapd  (%r8,%r11,8), %xmm4

    /* Compute alpha * A[i][k] * B[k][j..j+1] */
    mulpd   %xmm5, %xmm4

    /* Load C[i][j], C[i][j+1] */
    /* C[i][0] was at r8 during beta loop, but r8 was overwritten. Recompute or save. */
    /* We need C[i][j]. C[i][0] = C + i*nj. Let me recompute. */
    mov     %rax, %r9
    mul     %rbx, %r9       /* i * nj */
    lea     (%r12,%r9,8,%r11,8), %r9  /* r9 = &C[i][j] */

    movapd  (%r9), %xmm3
    addpd   %xmm4, %xmm3
    movapd  %xmm3, (%r9)

    add     $2, %r11
    jmp     .Lj_loop

.Ldone_j:

    /* Next k */
    inc     %rcx
    jmp     .Lk_loop

.Lnext_row:
    /* Next row */
    inc     %rax
    jmp     .Lrow_loop

.Lend_row_loop:

    /* Restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx

    ret

    .size gemm, .-gemm
