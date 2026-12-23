/*
 * void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * Argument registers (System V):
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]     (scalar, row-wise)
 * Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]     (AVX, vectorized over i)
 *
 * Each element is accumulated in the same order as the reference C code,
 * and FMA is not used, so results are bit-identical to the reference.
 */

    .text
    .globl mvt
    .type  mvt, @function

mvt:
    /* ---------- Part 1: x1 ---------- */
    xor     %r10d, %r10d           /* i = 0                        */
    mov     %r9, %r11              /* r11 = pointer to row i of A  */
.L1_row:
    cmp     %rdi, %r10
    jge     .L1_done
    movsd   (%rsi,%r10,8), %xmm0   /* sum = x1[i]                  */
    xor     %eax, %eax             /* j = 0                        */
.L1_col:
    cmp     %rdi, %rax
    jge     .L1_col_end
    movsd   (%r11,%rax,8), %xmm1   /* A[i*n + j]                   */
    mulsd   (%rcx,%rax,8), %xmm1   /* * y_1[j]                     */
    addsd   %xmm1, %xmm0           /* sum += product               */
    inc     %rax
    jmp     .L1_col
.L1_col_end:
    movsd   %xmm0, (%rsi,%r10,8)  /* x1[i] = sum                  */
    lea     (%r11,%rdi,8), %r11    /* next row of A                */
    inc     %r10
    jmp     .L1_row
.L1_done:

    /* ---------- Part 2: x2 ---------- */
    xor     %r10d, %r10d           /* j = 0                        */
    mov     %r9, %r11              /* r11 = pointer to row j of A  */
    lea     -3(%rdi), %rsi         /* rsi = n - 3 (vector bound)   */
.L2_row:
    cmp     %rdi, %r10
    jge     .L2_done
    vbroadcastsd (%r8,%r10,8), %ymm0   /* t = y_2[j] in all lanes  */
    xor     %eax, %eax             /* i = 0                        */
.L2_vec:
    cmp     %rsi, %rax             /* while i + 4 <= n             */
    jge     .L2_tail
    vmovupd (%r11,%rax,8), %ymm1   /* A[j*n + i .. i+3]            */
    vmulpd  %ymm0, %ymm1, %ymm1    /* * t                          */
    vmovupd (%rdx,%rax,8), %ymm2   /* x2[i .. i+3]                 */
    vaddpd  %ymm1, %ymm2, %ymm2    /* x2 += A*t                    */
    vmovupd %ymm2, (%rdx,%rax,8)
    add     $4, %rax
    jmp     .L2_vec
.L2_tail:
    cmp     %rdi, %rax
    jge     .L2_row_end
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    inc     %rax
    jmp     .L2_tail
.L2_row_end:
    lea     (%r11,%rdi,8), %r11    /* next row of A                */
    inc     %r10
    jmp     .L2_row
.L2_done:
    vzeroupper
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
