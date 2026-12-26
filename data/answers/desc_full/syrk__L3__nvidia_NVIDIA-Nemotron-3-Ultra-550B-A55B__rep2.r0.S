/* 
 * syrk: symmetric rank-k update
 * C := alpha * A * A^T + beta * C (lower triangle only)
 * 
 * Arguments (System V AMD64):
 *   rdi = n (long)
 *   rsi = m (long)
 *   xmm0 = alpha (double)
 *   xmm1 = beta (double)
 *   rdx = C (double*, n x n row-major)
 *   rcx = A (const double*, n x m row-major)
 */

.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move integer arguments to preserved registers */
    mov     %rdi, %r10          /* r10 = n */
    mov     %rsi, %r11          /* r11 = m */
    mov     %rdx, %r12          /* r12 = C */
    mov     %rcx, %r13          /* r13 = A */

    /* Precompute n*8 and m*8 */
    mov     %r10, %rax
    shl     $3, %rax            /* rax = n*8 */
    mov     %rax, %r14          /* r14 = n8 */
    mov     %r11, %rax
    shl     $3, %rax            /* rax = m*8 */
    mov     %rax, %r15          /* r15 = m8 */

    /* Compute m4 = m & ~3 (largest multiple of 4 <= m) and rem = m & 3 */
    mov     %r11, %r8
    and     $-4, %r8            /* r8 = m4 */
    mov     %r11, %rdi
    and     $3, %rdi            /* rdi = rem */

    /* Broadcast alpha and beta are kept in xmm0, xmm1 (scalar) */

    /* Outer loop over i = 0..n-1 */
    xor     %rbx, %rbx          /* i = 0 */
.i_loop:
    cmp     %r10, %rbx
    jge     .done

    /* base_i_A = A + i * m8 */
    mov     %rbx, %rax
    imul    %r15, %rax          /* rax = i * m8 */
    add     %r13, %rax          /* rax = &A[i][0] */

    /* base_i_C = C + i * n8 */
    mov     %rbx, %rdx
    imul    %r14, %rdx          /* rdx = i * n8 */
    add     %r12, %rdx          /* rdx = &C[i][0] */

    /* Inner loop over j = 0..i */
    xor     %rbp, %rbp          /* j = 0 */
.j_loop:
    cmp     %rbx, %rbp
    jg      .next_i

    /* Load C[i][j] and multiply by beta */
    vmovsd  (%rdx,%rbp,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6     /* xmm6 = beta * C[i][j] */

    /* base_j_A = A + j * m8 */
    mov     %rbp, %rcx
    imul    %r15, %rcx
    add     %r13, %rcx          /* rcx = &A[j][0] */

    /* Dot product of row i (rax) and row j (rcx) */
    vxorpd  %ymm7, %ymm7, %ymm7     /* ymm7 = vector accumulator */
    xor     %r9, %r9                /* k = 0 */

    /* Vectorized loop over k (step 4) */
.k_vec_loop:
    cmp     %r8, %r9
    jge     .k_vec_done
    vmovupd (%rax,%r9,8), %ymm4     /* load 4 elements from row i */
    vmovupd (%rcx,%r9,8), %ymm5     /* load 4 elements from row j */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7
    add     $4, %r9
    jmp     .k_vec_loop

.k_vec_done:
    /* Handle remainder elements (rem = m & 3) */
    test    %rdi, %rdi
    jz      .rem_done

    /* rem >= 1: lane 0 */
    mov     %r8, %rsi               /* k = m4 */
    vmovsd  (%rax,%rsi,8), %xmm4
    vmovsd  (%rcx,%rsi,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %ymm7, %ymm7     /* add to lane 0 */
    cmp     $1, %rdi
    jle     .rem_done

    /* rem >= 2: lane 1 */
    inc     %rsi
    vmovsd  (%rax,%rsi,8), %xmm4
    vmovsd  (%rcx,%rsi,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vxorpd  %ymm8, %ymm8, %ymm8
    vmovd   %xmm5, %xmm8
    vpermilpd $0x51, %ymm8, %ymm8   /* move lane 0 -> lane 1 */
    vaddpd  %ymm8, %ymm7, %ymm7
    cmp     $2, %rdi
    jle     .rem_done

    /* rem == 3: lane 2 */
    inc     %rsi
    vmovsd  (%rax,%rsi,8), %xmm4
    vmovsd  (%rcx,%rsi,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vxorpd  %ymm8, %ymm8, %ymm8
    vmovd   %xmm5, %xmm8
    vinsertf128 $1, %xmm8, %ymm8, %ymm8  /* insert into high 128-bit lane */
    vaddpd  %ymm8, %ymm7, %ymm7

.rem_done:
    /* Horizontal sum of ymm7 -> scalar in xmm7 */
    vextractf128 $1, %ymm7, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7     /* xmm7[0] = total dot product */

    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm7, %xmm7

    /* Add to scaled C value */
    vaddsd  %xmm7, %xmm6, %xmm6

    /* Store result back to C[i][j] */
    vmovsd  %xmm6, (%rdx,%rbp,8)

    inc     %rbp
    jmp     .j_loop

.next_i:
    inc     %rbx
    jmp     .i_loop

.done:
    /* Restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size syrk, .-syrk
