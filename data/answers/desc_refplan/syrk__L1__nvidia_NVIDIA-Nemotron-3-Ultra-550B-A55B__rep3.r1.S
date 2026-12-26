/*
 * syrk: symmetric rank-k update
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C is n x n (row-major), A is n x m (row-major).
 * Only lower triangle of C (j <= i) is updated:
 *   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 */
.section .text
.align 16
.globl syrk
.type syrk, @function
syrk:
    .cfi_startproc
    /* Prologue: save callee-saved rbx */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    /*--------------------------------------------------------------
     * Register mapping (System V ABI):
     *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
     *   rdx = C, rcx = A
     *--------------------------------------------------------------*/
    movq    %rsi, %rbx          # rbx = m
    andq    $-4, %rbx           # rbx = m & -4  (multiple of 4 for vector loop)

    movq    %rdx, %r9           # r9 = current row of C (starts at C)
    xorq    %rdx, %rdx          # rdx = i = 0
    movq    %rcx, %r8           # r8 = pointer to row i of A (starts at A)

.L_outer_loop:
    cmpq    %rdi, %rdx          # compare i with n
    jge     .L_outer_done

    /* Inner loop over j = 0 .. i */
    xorq    %r11, %r11          # r11 = j = 0
    movq    %rcx, %r10          # r10 = pointer to row j of A (starts at A)

.L_inner_loop:
    cmpq    %rdx, %r11          # compare j with i
    jg      .L_inner_done       # if j > i, break (only lower triangle)

    /*--------------------------------------------------------------
     * Compute dot product of A[i] (r8) and A[j] (r10), length m.
     * Vector part: 4 doubles per iteration (256-bit YMM).
     *--------------------------------------------------------------*/
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = 0 (vector accumulator)
    xorq    %rax, %rax              # rax = k = 0
    testq   %rbx, %rbx
    jz      .L_scalar_tail          # skip vector loop if m < 4

.L_vector_loop:
    vmovupd (%r8,%rax,8), %ymm3          # load A[i][k..k+3]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3  # multiply by A[j][k..k+3]
    vaddpd  %ymm3, %ymm2, %ymm2          # accumulate
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .L_vector_loop

    /* Reduce ymm2 (4 lanes) to a scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3        # high 128 bits -> xmm3
    vaddpd  %xmm3, %xmm2, %xmm2          # add high to low (xmm2 = low 128 of ymm2)
    vhaddpd %xmm2, %xmm2, %xmm2          # horizontal add: xmm2[0]+xmm2[1], xmm2[2]+xmm2[3]
    vhaddpd %xmm2, %xmm2, %xmm2          # xmm2[0] = sum of all 4 elements

.L_scalar_tail:
    cmpq    %rsi, %rax          # compare k with m
    jge     .L_dot_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .L_scalar_tail

.L_dot_done:
    /*--------------------------------------------------------------
     * Update C[i][j] = beta * C[i][j] + alpha * dot
     * C[i][j] is at r9 + 8*j (r9 points to row i of C).
     *--------------------------------------------------------------*/
    vmovsd  (%r9,%r11,8), %xmm3       # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3       # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2       # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3       # result
    vmovsd  %xmm3, (%r9,%r11,8)       # store back

    /* Advance j */
    incq    %r11
    leaq    (%r10,%rsi,8), %r10       # r10 += m * 8 (next row of A)
    jmp     .L_inner_loop

.L_inner_done:
    /* Advance i */
    incq    %rdx
    leaq    (%r9,%rdi,8), %r9         # r9 += n * 8 (next row of C)
    leaq    (%r8,%rsi,8), %r8         # r8 += m * 8 (next row of A)
    jmp     .L_outer_loop

.L_outer_done:
    /* Epilogue */
    popq    %rbx
    vzeroupper
    ret
    .cfi_endproc

.size syrk, .-syrk
