/* gemm.S - C <- beta*C; then for each row i, k: C[i][j] += (alpha*A[i][k]) * B[k][j]
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 * Uses SSE2 only (packed pairs over j, scalar tail when nj is odd).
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

    /* Broadcast alpha -> xmm14 and beta -> xmm15 (both lanes) */
    movapd    %xmm0, %xmm14
    unpcklpd  %xmm14, %xmm14
    movapd    %xmm1, %xmm15
    unpcklpd  %xmm15, %xmm15

    /* r10 = byte stride of a C row and of a B row = nj*8
       r11 = byte stride of an A row               = nk*8 */
    mov  %rsi, %r10
    shl  $3, %r10
    mov  %rdx, %r11
    shl  $3, %r11

    mov  %rcx, %rbx          /* rbx = current C row pointer */
    mov  %r8,  %r13          /* r13 = current A row pointer */

    test %rdi, %rdi
    jz   .Ldone

.Lrow:
    /* ---- C[i][j] *= beta for all j in this row ---- */
    xor  %r12, %r12          /* j = 0 */
.Lscale2:
    lea  2(%r12), %rax
    cmp  %rax, %rsi          /* rsi - (j+2) */
    jb   .Lscale1            /* fewer than 2 columns left */
    movupd (%rbx,%r12,8), %xmm0
    mulpd  %xmm15, %xmm0
    movupd %xmm0, (%rbx,%r12,8)
    add  $2, %r12
    jmp  .Lscale2
.Lscale1:
    cmp  %rsi, %r12
    jae  .Lscale_done        /* j >= nj: nothing left */
    movsd (%rbx,%r12,8), %xmm0
    mulsd  %xmm15, %xmm0
    movsd %xmm0, (%rbx,%r12,8)
.Lscale_done:

    /* ---- for k: C[i][j] += (alpha*A[i][k]) * B[k][j] ---- */
    xor  %r14, %r14          /* k = 0 */
    mov  %r9,  %r15          /* r15 = pointer to row k of B */
.Lk:
    cmp  %rdx, %r14
    jae  .Lk_done

    movsd (%r13,%r14,8), %xmm2   /* A[i][k] */
    mulsd  %xmm14, %xmm2         /* t = alpha * A[i][k] */
    unpcklpd %xmm2, %xmm2        /* broadcast t to both lanes */

    xor  %r12, %r12              /* j = 0 */
.Lj2:
    lea  2(%r12), %rax
    cmp  %rax, %rsi
    jb   .Lj1
    movupd (%r15,%r12,8), %xmm3  /* B[k][j..j+1] */
    mulpd  %xmm2, %xmm3          /* t * B[k][j..j+1] */
    movupd (%rbx,%r12,8), %xmm4  /* C[i][j..j+1] */
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%rbx,%r12,8)
    add  $2, %r12
    jmp  .Lj2
.Lj1:
    cmp  %rsi, %r12
    jae  .Lj_done
    movsd (%r15,%r12,8), %xmm3
    mulsd  %xmm2, %xmm3
    movsd (%rbx,%r12,8), %xmm4
    addsd  %xmm3, %xmm4
    movsd %xmm4, (%rbx,%r12,8)
.Lj_done:

    add  %r10, %r15              /* next row of B */
    inc  %r14
    jmp  .Lk
.Lk_done:

    add  %r10, %rbx              /* next row of C */
    add  %r11, %r13              /* next row of A */
    dec  %rdi
    jnz  .Lrow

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
