/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Row-major: C := beta*C + alpha*A*B, with C updated in place using
 * exactly the operation order of the reference loops (beta scale first,
 * then += over k in order), so results match a scalar implementation
 * without FMA contraction bit for bit.
 *
 * Strategy: per C row i, walk the row in 8-double / 4-double chunks,
 * keep the chunk in ymm accumulators across the whole k loop, then store.
 * A[i][k]*alpha is computed once per k and broadcast.  Leftover 1..3
 * columns are done scalar.  No partial-vector over-reads past row ends.
 *
 * x86-64 Linux, GNU as, AT&T syntax, System V ABI.  SSE2/AVX/AVX2 only.
 */

    .text
    .globl  gemm
    .type   gemm, @function
    .p2align 4
gemm:
    /* args: ni=rdi nj=rsi nk=rdx | alpha=xmm0 beta=xmm1 | C=rcx A=r8 B=r9 */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r11
    shl     $3, %r11              /* r11 = nj*8 : bytes per C row / B row */
    mov     %rdx, %r15            /* r15 = nk                             */
    mov     %rdx, %r14
    shl     $3, %r14              /* r14 = nk*8 : bytes per A row         */
    mov     %rcx, %rbx            /* rbx = current C row                  */
    mov     %r8,  %r12            /* r12 = current A row                  */
    mov     %r9,  %r13            /* r13 = B                              */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = beta broadcast (xmm1 kept)    */

.Lrow:
    mov     %rbx, %rcx            /* rcx = chunk pointer inside C row     */
    lea     (%rbx,%r11,1), %r8    /* r8  = one past end of C row          */

    /* ---------- pass 1: 8 doubles (two 4-wide chunks) per k sweep ------ */
.Lvec2:
    mov     %r8, %r9
    sub     %rcx, %r9             /* r9 = remaining bytes in row (>=0)    */
    cmp     $64, %r9
    jb      .Lvec1
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4   /* acc0 = C*beta                        */
    vmovupd 32(%rcx), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5   /* acc1 = C*beta                        */
    mov     %rcx, %r10
    sub     %rbx, %r10
    add     %r13, %r10            /* r10 = B + chunk offset               */
    mov     %r12, %rax
    mov     %r15, %rdx            /* k counter                            */
.Lk2:
    vmovsd  (%rax), %xmm2
    add     $8, %rax
    vmulsd  %xmm0, %xmm2, %xmm2   /* xmm2 = A[i][k]*alpha                 */
    vbroadcastsd %xmm2, %ymm3
    vmulpd  (%r10), %ymm3, %ymm6  /* B[k][0..3] * (A*alpha)               */
    vaddpd  %ymm6, %ymm4, %ymm4
    vmulpd  32(%r10), %ymm3, %ymm7/* B[k][4..7] * (A*alpha)               */
    vaddpd  %ymm7, %ymm5, %ymm5
    add     %r11, %r10            /* next B row                           */
    dec     %rdx
    jnz     .Lk2
    vmovupd %ymm4, (%rcx)
    vmovupd %ymm5, 32(%rcx)
    add     $64, %rcx
    jmp     .Lvec2

    /* ---------- pass 2: 4 doubles per k sweep -------------------------- */
.Lvec1:
    mov     %r8, %r9
    sub     %rcx, %r9
    cmp     $32, %r9
    jb      .Ltail
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4   /* acc = C*beta                         */
    mov     %rcx, %r10
    sub     %rbx, %r10
    add     %r13, %r10
    mov     %r12, %rax
    mov     %r15, %rdx
.Lk1:
    vmovsd  (%rax), %xmm2
    add     $8, %rax
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm3
    vmulpd  (%r10), %ymm3, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    add     %r11, %r10
    dec     %rdx
    jnz     .Lk1
    vmovupd %ymm4, (%rcx)
    add     $32, %rcx
    jmp     .Lvec1

    /* ---------- pass 3: remaining 1..3 doubles, scalar ----------------- */
.Ltail:
    cmp     %r8, %rcx
    jae     .Lrowdone
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4   /* acc = C*beta                         */
    mov     %rcx, %r10
    sub     %rbx, %r10
    add     %r13, %r10            /* r10 = B at this column offset        */
    mov     %r12, %rax
    mov     %r15, %rdx
.Lkt:
    vmovsd  (%rax), %xmm2
    add     $8, %rax
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5   /* B[k][j] * (A[i][k]*alpha)            */
    vaddsd  %xmm5, %xmm4, %xmm4
    add     %r11, %r10
    dec     %rdx
    jnz     .Lkt
    vmovsd  %xmm4, (%rcx)
    add     $8, %rcx
    jmp     .Ltail

.Lrowdone:
    add     %r11, %rbx            /* advance to next C row                */
    add     %r14, %r12            /* advance to next A row                */
    dec     %rdi
    jnz     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
