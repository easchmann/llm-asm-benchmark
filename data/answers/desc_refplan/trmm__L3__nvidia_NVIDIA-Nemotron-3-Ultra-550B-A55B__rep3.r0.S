.globl trmm
.type trmm, @function
trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    /* Registers on entry (System V AMD64):
       rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */

    /* stride_A = m * 8 */
    movq    %rdi, %r13
    shlq    $3, %r13

    /* stride_B = n * 8 */
    movq    %rsi, %r14
    shlq    $3, %r14

    /* n_vec = n & -4 (largest multiple of 4 <= n) */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* row_i_ptr = B (start of row i) */
    movq    %rcx, %r8

    /* col_i_base = A + i*8 (base of column i in A) */
    movq    %rdx, %r15

    /* i = 0 */
    xorq    %r9, %r9

.loop_i:
    cmpq    %rdi, %r9          /* i < m ? */
    jge     .end_i

    /* ----- Vector part (columns 0 .. n_vec-1, step 4) ----- */
    xorq    %rbx, %rbx         /* j = 0 */

.loop_j_vec:
    cmpq    %r12, %rbx
    jge     .end_j_vec

    /* Load accumulator = B[i][j:j+4] */
    vmovupd (%r8,%rbx,8), %ymm1

    /* Initialize k = i+1 */
    movq    %r9, %r11
    incq    %r11
    cmpq    %rdi, %r11
    jge     .skip_k_loop_vec   /* no k iterations if i+1 >= m */

    /* rax = A + i*8 + (i+1)*stride_A = &A[i+1][i] */
    movq    %r11, %rax
    imulq   %r13, %rax         /* (i+1)*stride_A */
    addq    %r15, %rax         /* + col_i_base */

    /* r10 = row_i_ptr + stride_B = &B[i+1][0] */
    leaq    (%r8,%r14), %r10

.k_loop_vec:
    /* Broadcast A[k][i] */
    vbroadcastsd (%rax), %ymm2

    /* Load B[k][j:j+4] */
    vmovupd (%r10,%rbx,8), %ymm3

    /* ymm3 = A[k][i] * B[k][j:j+4] */
    vmulpd  %ymm2, %ymm3, %ymm3

    /* Accumulate */
    vaddpd  %ymm3, %ymm1, %ymm1

    /* Next k */
    addq    %r13, %rax         /* advance A pointer by stride_A */
    addq    %r14, %r10         /* advance B row pointer by stride_B */
    incq    %r11
    cmpq    %rdi, %r11
    jl      .k_loop_vec

.skip_k_loop_vec:
    /* Scale by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store result */
    vmovupd %ymm1, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .loop_j_vec

.end_j_vec:
    /* ----- Scalar remainder (columns n_vec .. n-1) ----- */
.loop_j_scalar:
    cmpq    %rsi, %rbx
    jge     .end_j_scalar

    /* Load scalar accumulator */
    movsd   (%r8,%rbx,8), %xmm1

    /* Initialize k = i+1 */
    movq    %r9, %r11
    incq    %r11
    cmpq    %rdi, %r11
    jge     .skip_k_loop_scalar

    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r15, %rax

    leaq    (%r8,%r14), %r10

.k_loop_scalar:
    movsd   (%rax), %xmm2
    movsd   (%r10,%rbx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    addq    %r13, %rax
    addq    %r14, %r10
    incq    %r11
    cmpq    %rdi, %r11
    jl      .k_loop_scalar

.skip_k_loop_scalar:
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%rbx,8)

    incq    %rbx
    jmp     .loop_j_scalar

.end_j_scalar:
    /* Advance to next row i */
    addq    %r14, %r8          /* row_i_ptr += stride_B */
    addq    $8, %r15           /* col_i_base += 8 */
    incq    %r9
    jmp     .loop_i

.end_i:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
