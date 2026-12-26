/* gemm.S
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rcx = C
 *   r8  = A
 *   r9  = B
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* broadcast alpha and beta into ymm registers that stay live
       for the whole function */
    vbroadcastsd %xmm0, %ymm0      /* ymm0 = alpha in every lane, xmm0 low = alpha */
    vbroadcastsd %xmm1, %ymm1      /* ymm1 = beta  in every lane, xmm1 low = beta  */

    movq %rdi, %r10                /* r10 = ni */
    movq %rsi, %r11                /* r11 = nj */
    movq %rdx, %r12                /* r12 = nk */
    movq %rcx, %r13                /* r13 = C  */
    movq %r8,  %r14                /* r14 = A  */
    movq %r9,  %r15                /* r15 = B  */

    xorq %rbp, %rbp                 /* i = 0 */

.Lrow_loop:
    cmpq %r10, %rbp
    jge .Ldone

    /* rowC = C + i*nj */
    movq %rbp, %rax
    imulq %r11, %rax
    leaq (%r13,%rax,8), %rbx        /* rbx = rowC pointer (kept across k-loop) */

    /* rowA = A + i*nk */
    movq %rbp, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9         /* r9 = rowA pointer */

    /* ---- scale rowC by beta ---- */
    movq %r11, %rcx                 /* counter = nj */
    movq %rbx, %rdx                 /* ptr = rowC */

.Lscale_vec:
    cmpq $4, %rcx
    jl .Lscale_tail
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq $32, %rdx
    subq $4, %rcx
    jmp .Lscale_vec

.Lscale_tail:
    testq %rcx, %rcx
    jz .Lscale_done
    vmovsd (%rdx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    addq $8, %rdx
    decq %rcx
    jmp .Lscale_tail

.Lscale_done:

    /* ---- k loop ---- */
    xorq %r8, %r8                   /* k = 0 */

.Lk_loop:
    cmpq %r12, %r8
    jge .Lk_done

    /* a = rowA[k] */
    vmovsd (%r9,%r8,8), %xmm2
    /* t = alpha * a */
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm3        /* ymm3 = t in every lane */

    /* rowB = B + k*nj */
    movq %r8, %rax
    imulq %r11, %rax
    leaq (%r15,%rax,8), %rsi         /* rsi = rowB pointer */

    movq %r11, %rcx                  /* counter = nj */
    movq %rbx, %rdx                  /* ptr = rowC (reset for this k) */

.Lj_vec:
    cmpq $4, %rcx
    jl .Lj_tail
    vmovupd (%rdx), %ymm5
    vmovupd (%rsi), %ymm6
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm5, %ymm6, %ymm5
    vmovupd %ymm5, (%rdx)
    addq $32, %rdx
    addq $32, %rsi
    subq $4, %rcx
    jmp .Lj_vec

.Lj_tail:
    testq %rcx, %rcx
    jz .Lj_done
    vmovsd (%rdx), %xmm5
    vmovsd (%rsi), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm5, %xmm6, %xmm5
    vmovsd %xmm5, (%rdx)
    addq $8, %rdx
    addq $8, %rsi
    decq %rcx
    jmp .Lj_tail

.Lj_done:
    incq %r8
    jmp .Lk_loop

.Lk_done:
    incq %rbp
    jmp .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
