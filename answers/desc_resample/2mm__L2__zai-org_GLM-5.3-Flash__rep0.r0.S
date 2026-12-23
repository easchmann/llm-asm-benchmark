/* mm2.s — D = alpha*A*B*C + beta*D
 *
 * Step 1: tmp = alpha * (A ni x nk) * (B nk x nj)     -> tmp is ni x nj
 * Step 2: D    = beta * D + tmp * (C nj x nl)         -> D is ni x nl
 *
 * SysV x86-64 arguments:
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl
 *   xmm0=alpha, xmm1=beta
 *   r8=tmp, r9=A
 *   stack: 56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D   (after 6 pushes + retaddr)
 */
    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12             /* ni */

/* ------------------------------------------------------------------
 * Step 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 * ------------------------------------------------------------------ */
    movq %r9,  %rbx             /* rbx = &A[i][0]      (row base)   */
    movq %r8,  %r11             /* r11 = &tmp[i][0]    (row base)   */
    movq 56(%rsp), %rdi         /* rdi = B base                     */
    xorq %r13, %r13             /* i = 0                            */
.Li1:
    xorq %r14, %r14             /* j = 0                            */
.Lj1:
    pxor  %xmm2, %xmm2          /* acc = 0                          */
    movq %rbx, %r10             /* r10 = &A[i][k], k = 0            */
    movq %rdi, %rax             /* rax = &B[k][j]                   */
    leaq (%rax,%r14,8), %rax
    xorq %r15, %r15             /* k = 0                            */
.Lk1:
    movsd (%r10), %xmm3         /* A[i][k]                          */
    movsd (%rax), %xmm4         /* B[k][j]                          */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %r10               /* next k in A row                  */
    leaq (%rax,%rsi,8), %rax    /* &B[k+1][j]                       */
    incq %r15
    cmpq %rdx, %r15             /* k < nk ?                         */
    jb .Lk1
    mulsd %xmm0, %xmm2          /* acc *= alpha                     */
    movsd %xmm2, (%r11,%r14,8)  /* tmp[i][j] = acc                  */
    incq %r14
    cmpq %rsi, %r14             /* j < nj ?                         */
    jb .Lj1
    leaq (%rbx,%rdx,8), %rbx    /* advance A row                    */
    leaq (%r11,%rsi,8), %r11    /* advance tmp row                  */
    incq %r13
    cmpq %r12, %r13             /* i < ni ?                         */
    jb .Li1

/* ------------------------------------------------------------------
 * Step 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
 * ------------------------------------------------------------------ */
    movq %r8,  %r11             /* r11 = &tmp[i][0]    (row base)   */
    movq 72(%rsp), %rbx         /* rbx = &D[i][0]      (row base)   */
    movq 64(%rsp), %rdi         /* rdi = C base                     */
    movq %rbx, %r10             /* r10 = &D[i][l]                   */
    xorq %r13, %r13             /* i = 0                            */
.Li2:
    movq %rdi, %rbp             /* rbp = &C[j][l] = C + l           */
    xorq %r14, %r14             /* l = 0                            */
.Ll2:
    movsd (%r10), %xmm2         /* D[i][l]                          */
    mulsd %xmm1, %xmm2          /* beta * D[i][l]                   */
    movq %rbp, %rax             /* rax = &C[j][l]                   */
    movq %r11, %rdx             /* rdx = &tmp[i][j]                 */
    xorq %r15, %r15             /* j = 0                            */
.Lj2:
    movsd (%rdx), %xmm3         /* tmp[i][j]                        */
    movsd (%rax), %xmm4         /* C[j][l]                          */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rdx               /* next j in tmp row                */
    leaq (%rax,%rcx,8), %rax    /* &C[j+1][l]                       */
    incq %r15
    cmpq %rsi, %r15             /* j < nj ?                         */
    jb .Lj2
    movsd %xmm2, (%r10)         /* D[i][l] = result                 */
    addq $8, %r10               /* next l in D row                  */
    addq $8, %rbp               /* next l column of C               */
    incq %r14
    cmpq %rcx, %r14             /* l < nl ?                         */
    jb .Ll2
    leaq (%r11,%rsi,8), %r11    /* advance tmp row                  */
    leaq (%rbx,%rcx,8), %rbx    /* advance D row                    */
    movq %rbx, %r10
    incq %r13
    cmpq %r12, %r13             /* i < ni ?                         */
    jb .Li2

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
