/* mm2: D = beta*D + (alpha*A*B)*C ,  tmp = alpha*A*B
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
 * r8=tmp r9=A   16(%rbp)=B 24(%rbp)=C 32(%rbp)=D
 *
 * Strategy: for each row i, process the output row in blocks of
 * 16 / 4 / 1 columns, keeping the accumulators in registers across
 * the whole reduction loop.  Only AVX/AVX2 (no FMA, no AVX-512).
 */

    .text
    .globl  mm2
    .type   mm2,@function
mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    mov     %rcx, %rbx              /* nl */
    mov     16(%rbp), %r11          /* B  */
    mov     24(%rbp), %r14          /* C  */
    mov     32(%rbp), %r15          /* D  */

    vbroadcastsd %xmm0, %ymm14      /* alpha x4 */
    vbroadcastsd %xmm1, %ymm15      /* beta  x4 */

    lea     0(,%rsi,8), %rax
    mov     %rax, -48(%rbp)         /* nj*8 */
    lea     0(,%rbx,8), %rax
    mov     %rax, -56(%rbp)         /* nl*8 */

/* ======================================================================
 *  Phase 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * ====================================================================== */
    mov     %rdi, %r10              /* i counter      */
    mov     %r8,  %rax              /* tmp row ptr    */
    mov     %r9,  %r13              /* A row ptr      */

.LP1_i:
    xor     %r12, %r12              /* j = 0 */

/* ---- 16 columns at a time ---- */
.LP1_j16:
    lea     16(%r12), %rcx
    cmp     %rsi, %rcx
    jg      .LP1_j4
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    lea     (%r11,%r12,8), %r9      /* &B[0][j] */
    xor     %rcx, %rcx              /* k = 0 */
.LP1_k16:
    vbroadcastsd (%r13,%rcx,8), %ymm0
    vmulpd  (%r9),    %ymm0, %ymm1
    vaddpd  %ymm1,    %ymm4, %ymm4
    vmulpd  32(%r9),  %ymm0, %ymm2
    vaddpd  %ymm2,    %ymm5, %ymm5
    vmulpd  64(%r9),  %ymm0, %ymm3
    vaddpd  %ymm3,    %ymm6, %ymm6
    vmulpd  96(%r9),  %ymm0, %ymm1
    vaddpd  %ymm1,    %ymm7, %ymm7
    add     -48(%rbp), %r9          /* next B row */
    inc     %rcx
    cmp     %rdx, %rcx
    jl      .LP1_k16
    vmulpd  %ymm14, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r12,8)
    vmulpd  %ymm14, %ymm5, %ymm5
    vmovupd %ymm5, 32(%rax,%r12,8)
    vmulpd  %ymm14, %ymm6, %ymm6
    vmovupd %ymm6, 64(%rax,%r12,8)
    vmulpd  %ymm14, %ymm7, %ymm7
    vmovupd %ymm7, 96(%rax,%r12,8)
    add     $16, %r12
    jmp     .LP1_j16

/* ---- 4 columns at a time ---- */
.LP1_j4:
    lea     4(%r12), %rcx
    cmp     %rsi, %rcx
    jg      .LP1_j1
    vxorpd  %xmm4, %xmm4, %xmm4
    lea     (%r11,%r12,8), %r9
    xor     %rcx, %rcx
.LP1_k4:
    vbroadcastsd (%r13,%rcx,8), %ymm0
    vmulpd  (%r9), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     -48(%rbp), %r9
    inc     %rcx
    cmp     %rdx, %rcx
    jl      .LP1_k4
    vmulpd  %ymm14, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r12,8)
    add     $4, %r12
    jmp     .LP1_j4

/* ---- one column at a time ---- */
.LP1_j1:
    cmp     %rsi, %r12
    jge     .LP1_i_next
    vxorpd  %xmm4, %xmm4, %xmm4
    lea     (%r11,%r12,8), %r9
    xor     %rcx, %rcx
.LP1_k1:
    vmovsd  (%r13,%rcx,8), %xmm0
    vmulsd  (%r9), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    add     -48(%rbp), %r9
    inc     %rcx
    cmp     %rdx, %rcx
    jl      .LP1_k1
    vmulsd  %xmm14, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%r12,8)
    inc     %r12
    jmp     .LP1_j1

.LP1_i_next:
    add     -48(%rbp), %rax         /* tmp += nj */
    lea     (%r13,%rdx,8), %r13     /* A   += nk */
    dec     %r10
    jnz     .LP1_i

/* ======================================================================
 *  Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 *            (reduction length = nj, row length = nl)
 * ====================================================================== */
    mov     %rdi, %r10              /* i counter   */
    mov     %r15, %rax              /* D row ptr   */
    mov     %r8,  %r13              /* tmp row ptr */

.LP2_i:
    xor     %r12, %r12              /* j = 0 */

/* ---- 16 columns at a time ---- */
.LP2_j16:
    lea     16(%r12), %rcx
    cmp     %rbx, %rcx
    jg      .LP2_j4
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    lea     (%r14,%r12,8), %r9      /* &C[0][j] */
    xor     %rcx, %rcx              /* k = 0 */
.LP2_k16:
    vbroadcastsd (%r13,%rcx,8), %ymm0
    vmulpd  (%r9),    %ymm0, %ymm1
    vaddpd  %ymm1,    %ymm4, %ymm4
    vmulpd  32(%r9),  %ymm0, %ymm2
    vaddpd  %ymm2,    %ymm5, %ymm5
    vmulpd  64(%r9),  %ymm0, %ymm3
    vaddpd  %ymm3,    %ymm6, %ymm6
    vmulpd  96(%r9),  %ymm0, %ymm1
    vaddpd  %ymm1,    %ymm7, %ymm7
    add     -56(%rbp), %r9          /* next C row */
    inc     %rcx
    cmp     %rsi, %rcx
    jl      .LP2_k16
    vmulpd  (%rax,%r12,8),   %ymm15, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r12,8)
    vmulpd  32(%rax,%r12,8), %ymm15, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, 32(%rax,%r12,8)
    vmulpd  64(%rax,%r12,8), %ymm15, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd %ymm6, 64(%rax,%r12,8)
    vmulpd  96(%rax,%r12,8), %ymm15, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7
    vmovupd %ymm7, 96(%rax,%r12,8)
    add     $16, %r12
    jmp     .LP2_j16

/* ---- 4 columns at a time ---- */
.LP2_j4:
    lea     4(%r12), %rcx
    cmp     %rbx, %rcx
    jg      .LP2_j1
    vxorpd  %xmm4, %xmm4, %xmm4
    lea     (%r14,%r12,8), %r9
    xor     %rcx, %rcx
.LP2_k4:
    vbroadcastsd (%r13,%rcx,8), %ymm0
    vmulpd  (%r9), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     -56(%rbp), %r9
    inc     %rcx
    cmp     %rsi, %rcx
    jl      .LP2_k4
    vmulpd  (%rax,%r12,8), %ymm15, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r12,8)
    add     $4, %r12
    jmp     .LP2_j4

/* ---- one column at a time ---- */
.LP2_j1:
    cmp     %rbx, %r12
    jge     .LP2_i_next
    vxorpd  %xmm4, %xmm4, %xmm4
    lea     (%r14,%r12,8), %r9
    xor     %rcx, %rcx
.LP2_k1:
    vmovsd  (%r13,%rcx,8), %xmm0
    vmulsd  (%r9), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    add     -56(%rbp), %r9
    inc     %rcx
    cmp     %rsi, %rcx
    jl      .LP2_k1
    vmulsd  (%rax,%r12,8), %xmm15, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%r12,8)
    inc     %r12
    jmp     .LP2_j1

.LP2_i_next:
    add     -56(%rbp), %rax         /* D   += nl */
    add     -48(%rbp), %r13         /* tmp += nj */
    dec     %r10
    jnz     .LP2_i

    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm2,.-mm2
    .section .note.GNU-stack,"",@progbits
