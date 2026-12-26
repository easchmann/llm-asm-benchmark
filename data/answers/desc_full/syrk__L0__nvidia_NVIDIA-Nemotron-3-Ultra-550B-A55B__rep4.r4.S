.section .text
.globl syrk
.type syrk, @function
.align 16
syrk:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    */
    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* m */
    movq    %rdx, %r14            /* C base */
    movq    %rcx, %r15            /* A base */

    /* Broadcast beta to YMM register for vector scaling */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = beta */
    /* alpha remains in xmm0 */

    /* Compute strides in bytes */
    movq    %r12, %rax
    salq    $3, %rax              /* n * 8 */
    movq    %rax, %r10            /* stride_C = n*8 */
    movq    %r13, %rax
    salq    $3, %rax              /* m * 8 */
    movq    %rax, %r11            /* stride_A = m*8 */

    /* Initialize row pointers for i=0 */
    movq    %r14, %r9             /* C_row_i = C */
    movq    %r15, %rdi            /* A_row_i = A */
    xorq    %r8, %r8              /* i = 0 */

.loop_i:
    cmpq    %r12, %r8
    jge     .end_i

    /* limit_j = i + 1 (number of elements to update in row i) */
    leaq    1(%r8), %rdx

    /* ---------- Scale C[i, 0..i] by beta (vectorized) ---------- */
    xorq    %rsi, %rsi            /* j = 0 */
.scale_loop:
    leaq    4(%rsi), %rcx
    cmpq    %rdx, %rcx
    jg      .scale_remainder

    vmovupd (%r9,%rsi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .scale_loop

.scale_remainder:
    cmpq    %rdx, %rsi
    jge     .scale_done
    vmovsd  (%r9,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rsi,8)
    incq    %rsi
    jmp     .scale_remainder

.scale_done:

    /* ---------- Accumulate alpha * A[i,:] * A[j,:]^T for j <= i ---------- */
    movq    %r15, %rsi            /* a_j_ptr = A (row 0) */
    movq    %r9, %rax             /* c_ptr = C_row_i */
    xorq    %rbx, %rbx            /* j = 0 */

.loop_j:
    cmpq    %rdx, %rbx
    jge     .end_j

    /* Compute dot product of row i and row j */
    vxorpd  %ymm4, %ymm4, %ymm4   /* accumulator */
    xorq    %rcx, %rcx            /* k = 0 */

.loop_k:
    cmpq    %r13, %rcx
    jge     .end_k

    leaq    4(%rcx), %rbp         /* use rbp as temporary for k+4 */
    cmpq    %r13, %rbp
    jg      .k_remainder

    /* Vectorized 4-element chunk */
    vmovupd (%rdi,%rcx,8), %ymm2      /* A[i, k:k+4] */
    vmovupd (%rsi,%rcx,8), %ymm3      /* A[j, k:k+4] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    movq    %rbp, %rcx                /* k += 4 */
    jmp     .loop_k

.k_remainder:
    cmpq    %r13, %rcx
    jge     .end_k
    /* Scalar remainder */
    vmovsd  (%rdi,%rcx,8), %xmm2      /* A[i, k] */
    vmovsd  (%rsi,%rcx,8), %xmm3      /* A[j, k] */
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    incq    %rcx
    jmp     .k_remainder

.end_k:
    /* Reduce ymm4 to scalar */
    vextractf128 $1, %ymm4, %xmm3
    vaddpd  %xmm3, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4       /* multiply by alpha */

    /* Load current C[i,j], add, store */
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    /* Advance to next j */
    incq    %rbx
    addq    %r11, %rsi                /* a_j_ptr += stride_A */
    addq    $8, %rax                  /* c_ptr += 8 */
    jmp     .loop_j

.end_j:

    /* Advance to next row i */
    addq    %r10, %r9                 /* C_row_i += stride_C */
    addq    %r11, %rdi                /* A_row_i += stride_A */
    incq    %r8
    jmp     .loop_i

.end_i:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
