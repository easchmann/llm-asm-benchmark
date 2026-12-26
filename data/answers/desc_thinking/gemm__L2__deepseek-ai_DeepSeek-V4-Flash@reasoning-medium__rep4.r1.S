    .text
    .globl gemm
    .type gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
            double *C, const double *A, const double *B) */
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          /* ni */
    mov %rsi, %r13          /* nj */
    mov %rdx, %r14          /* nk */
    mov %rcx, %r15          /* C */
    mov %r8,  %rbx          /* A */
    mov %r9,  %rbp          /* B */

    /* B row stride = nj * 8 bytes */
    mov %r13, %rax
    shl $3, %rax
    mov %rax, %rdi

    vbroadcastsd %xmm0, %ymm3   /* alpha */
    vbroadcastsd %xmm1, %ymm2   /* beta */

    xor %r8d, %r8d              /* i = 0 */

.Louter_i:
    /* a_row = A + i * nk */
    mov %r8, %rax
    imul %r14, %rax
    shl $3, %rax
    add %rbx, %rax
    mov %rax, %r11              /* a_row */

    /* c_row = C + i * nj */
    mov %r8, %rax
    imul %r13, %rax
    shl $3, %rax
    add %r15, %rax
    mov %rax, %r10              /* c_row */

    xor %r9d, %r9d              /* j = 0 */

    cmp $4, %r13
    jl .Lscalar_j

.Lloop_j4:
    /* c_ptr = c_row + j * 8 */
    mov %r9, %rax
    shl $3, %rax
    add %r10, %rax

    /* acc = beta * C[i][j..j+3] */
    vmovupd (%rax), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0

    /* b_ptr = B + j * 8 */
    mov %r9, %rdx
    shl $3, %rdx
    add %rbp, %rdx

    /* a_ptr = a_row */
    mov %r11, %rsi
    xor %ecx, %ecx              /* k = 0 */

.Lloop_k4:
    vmovsd (%rsi), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4  /* alpha * A[i][k] */
    vbroadcastsd %xmm4, %ymm4

    vmovupd (%rdx), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $8, %rsi
    add %rdi, %rdx
    inc %rcx
    cmp %r14, %rcx
    jne .Lloop_k4

    vmovupd %ymm0, (%rax)

    add $4, %r9
    mov %r13, %rax
    sub $4, %rax
    cmp %rax, %r9
    jle .Lloop_j4

.Lscalar_j:
    cmp %r13, %r9
    jge .Lnext_i

.Lloop_j_scalar:
    /* c_ptr = c_row + j * 8 */
    mov %r9, %rax
    shl $3, %rax
    add %r10, %rax

    /* acc = beta * C[i][j] */
    vmovsd (%rax), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0

    /* b_ptr = B + j * 8 */
    mov %r9, %rdx
    shl $3, %rdx
    add %rbp, %rdx

    /* a_ptr = a_row */
    mov %r11, %rsi
    xor %ecx, %ecx              /* k = 0 */

.Lloop_k_scalar:
    vmovsd (%rsi), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4  /* alpha * A[i][k] */

    vmovsd (%rdx), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0

    add $8, %rsi
    add %rdi, %rdx
    inc %rcx
    cmp %r14, %rcx
    jne .Lloop_k_scalar

    vmovsd %xmm0, (%rax)

    inc %r9
    cmp %r13, %r9
    jl .Lloop_j_scalar

.Lnext_i:
    inc %r8
    cmp %r12, %r8
    jl .Louter_i

.Lend:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
