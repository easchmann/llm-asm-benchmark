    .text
    .globl  mm3
    .type   mm3, @function

/*
 * Inlined matrix multiplication:
 *   OUT[M][N] = LEFT[M][K] * RIGHT[K][N]
 *
 * Register use while running one multiplication:
 *   r12 = remaining rows (M)
 *   r13 = N
 *   r14 = RIGHT base
 *   r15 = current OUT row
 *   rbx = current LEFT row
 *   rdi = column index
 *   r10 = row stride of RIGHT/OUT in bytes
 *   r11 = 3 * row stride
 *   -96(%rbp) = K
 */
.macro MM3_MATMUL M, N, K, LEFT, RIGHT, OUT
    mov     \M, %r12
    mov     \N, %r13
    mov     \K, %rax
    mov     %rax, -96(%rbp)
    mov     \LEFT, %rbx
    mov     \RIGHT, %r14
    mov     \OUT, %r15

    test    %r12, %r12
    jle     .Lmm3_done_\@

    mov     %r13, %r10
    shl     $3, %r10
    lea     (%r10,%r10,2), %r11

.Lmm3_row_\@:
    xor     %edi, %edi

    /* Enter the full 4-column vector loop only when N >= 4. */
    lea     -4(%r13), %rax
    cmp     %rax, %rdi
    jg      .Lmm3_tail_\@

.Lmm3_vec_\@:
    lea     (%r14,%rdi,8), %rdx
    mov     %rbx, %rsi

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     -96(%rbp), %rax
    mov     %rax, %rcx
    shr     $2, %rcx
    and     $3, %eax

    test    %rcx, %rcx
    je      .Lmm3_krem_\@

    /* Four independent accumulators hide vector-add latency. */
.Lmm3_k4_\@:
    vbroadcastsd 0(%rsi), %ymm4
    vmulpd  0(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vbroadcastsd 8(%rsi), %ymm5
    vmulpd  0(%rdx,%r10,1), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vbroadcastsd 16(%rsi), %ymm6
    vmulpd  0(%rdx,%r10,2), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vbroadcastsd 24(%rsi), %ymm7
    vmulpd  0(%rdx,%r11,1), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $32, %rsi
    lea     (%rdx,%r10,4), %rdx
    dec     %rcx
    jne     .Lmm3_k4_\@

.Lmm3_krem_\@:
    test    %eax, %eax
    je      .Lmm3_reduce_\@

.Lmm3_k1_\@:
    vbroadcastsd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $8, %rsi
    add     %r10, %rdx
    dec     %eax
    jne     .Lmm3_k1_\@

.Lmm3_reduce_\@:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rdi,8)

    add     $4, %rdi
    lea     -4(%r13), %rax
    cmp     %rax, %rdi
    jle     .Lmm3_vec_\@

.Lmm3_tail_\@:
    mov     %r13, %rcx
    sub     %rdi, %rcx
    jle     .Lmm3_next_row_\@

    /* Handles the remaining 1--3 columns with fault-suppressed masks. */
    dec     %rcx
    shl     $5, %rcx
    lea     .Lmm3_tail_masks(%rip), %rax
    add     %rax, %rcx
    vmovdqa (%rcx), %ymm15

    lea     (%r14,%rdi,8), %rdx
    mov     %rbx, %rsi
    mov     -96(%rbp), %rcx
    vxorpd  %ymm0, %ymm0, %ymm0

.Lmm3_mask_k_\@:
    vbroadcastsd (%rsi), %ymm1
    vmaskmovpd (%rdx), %ymm15, %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $8, %rsi
    add     %r10, %rdx
    dec     %rcx
    jne     .Lmm3_mask_k_\@

    vmaskmovpd %ymm0, %ymm15, (%r15,%rdi,8)

.Lmm3_next_row_\@:
    mov     -96(%rbp), %rax
    lea     (%rbx,%rax,8), %rbx
    add     %r10, %r15
    dec     %r12
    jne     .Lmm3_row_\@

.Lmm3_done_\@:
.endm


mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    /* Save the six register arguments; stack arguments remain addressed
       through rbp. */
    mov     %rdi, -48(%rbp)         /* ni */
    mov     %rsi, -56(%rbp)         /* nj */
    mov     %rdx, -64(%rbp)         /* nk */
    mov     %rcx, -72(%rbp)         /* nl */
    mov     %r8,  -80(%rbp)         /* nm */
    mov     %r9,  -88(%rbp)         /* E */

    /* E[ni][nj] = A[ni][nk] * B[nk][nj] */
    MM3_MATMUL -48(%rbp), -56(%rbp), -64(%rbp), 16(%rbp), 24(%rbp), -88(%rbp)

    /* F[nj][nl] = C[nj][nm] * D[nm][nl] */
    MM3_MATMUL -56(%rbp), -72(%rbp), -80(%rbp), 40(%rbp), 48(%rbp), 32(%rbp)

    /* G[ni][nl] = E[ni][nj] * F[nj][nl] */
    MM3_MATMUL -48(%rbp), -72(%rbp), -56(%rbp), -88(%rbp), 32(%rbp), 56(%rbp)

    vzeroupper

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm3, .-mm3


    .section .rodata
    .p2align 5
.Lmm3_tail_masks:
    .quad   -1, 0, 0, 0
    .quad   -1, -1, 0, 0
    .quad   -1, -1, -1, 0

    .section .note.GNU-stack,"",@progbits
