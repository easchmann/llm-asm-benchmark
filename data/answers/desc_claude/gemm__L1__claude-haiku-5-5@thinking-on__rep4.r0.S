/* gemm: C <- beta*C, then C <- C + alpha*A*B, all row-major doubles.
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * SysV arguments: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
 *                 rcx=C, r8=A, r9=B
 *
 * Uses scalar SSE2 only. The operation order matches the reference:
 * for each (i,k), t = alpha*A[i][k] is formed first, then t*B[k][j]
 * is added to C[i][j].
 */

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* Working registers:
     *   r10 = nj            r11 = nk
     *   rbx = i remaining   rbp = pointer to row i of C
     *   r12 = pointer to row i of A
     *   r13 = B base        r14 = j index
     *   r15 = k index       rdx = pointer to row k of B
     */
    mov  %rsi, %r10
    mov  %rdx, %r11
    mov  %rdi, %rbx
    mov  %rcx, %rbp
    mov  %r8,  %r12
    mov  %r9,  %r13

.Li_loop:
    test %rbx, %rbx
    jz   .Ldone

    /* C[i][j] <- beta * C[i][j] */
    xor  %r14, %r14
.Lbeta_loop:
    cmp  %r10, %r14
    jge  .Lbeta_done
    movsd (%rbp,%r14,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rbp,%r14,8)
    inc  %r14
    jmp  .Lbeta_loop
.Lbeta_done:

    /* for k in 0..nk-1 */
    xor  %r15, %r15
.Lk_loop:
    cmp  %r11, %r15
    jge  .Lk_done

    /* xmm2 = alpha * A[i][k] */
    movsd (%r12,%r15,8), %xmm2
    mulsd %xmm0, %xmm2

    /* rdx = &B[k][0] = B + k*nj*8 */
    mov  %r15, %rax
    imul %r10, %rax
    lea  (%r13,%rax,8), %rdx

    /* for j in 0..nj-1: C[i][j] += xmm2 * B[k][j] */
    xor  %r14, %r14
.Lj_loop:
    cmp  %r10, %r14
    jge  .Lj_done
    movsd (%rdx,%r14,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rbp,%r14,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rbp,%r14,8)
    inc  %r14
    jmp  .Lj_loop
.Lj_done:

    inc  %r15
    jmp  .Lk_loop
.Lk_done:

    /* Advance to next row: rbp += nj*8, r12 += nk*8 */
    mov  %r10, %rax
    shl  $3, %rax
    add  %rax, %rbp

    mov  %r11, %rax
    shl  $3, %rax
    add  %rax, %r12

    dec  %rbx
    jmp  .Li_loop

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
