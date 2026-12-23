/* trmm.S - x86-64 AVX2 implementation of trmm */
#include <linux/unistd.h>

.text
.global trmm
.type trmm, @function

trmm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* Compute strides */
    movq    %r12, %r10          /* stride_A = m * 8 */
    salq    $3, %r10
    movq    %r13, %rbp          /* stride_B = n * 8 */
    salq    $3, %rbp

    /* Initialize running pointers */
    movq    %r14, %r8           /* base_A_col = A */
    movq    %r15, %r9           /* rowB_i = B */
    xorq    %r11, %r11          /* i_stride_A = 0 */
    xorq    %rbx, %rbx          /* i = 0 */

    /* Broadcast alpha to ymm15 */
    vbroadcastsd %xmm0, %ymm15

.Louter_loop:
    /* inner_count = m - i - 1 */
    movq    %r12, %rdx
    subq    %rbx, %rdx
    decq    %rdx
    jle     .Lscale_row_only    /* if inner_count <= 0, just scale row i */

    /* Middle loop over j (columns of B) */
    xorq    %rsi, %rsi          /* j = 0 */

.Lmiddle_loop:
    cmpq    %r13, %rsi          /* if j >= n, go to next i */
    jge     .Louter_next

    /* Check if we can process 4 columns (j+4 <= n) */
    leaq    4(%rsi), %rdi
    cmpq    %r13, %rdi
    jg      .Lscalar_cleanup    /* remaining 1-3 columns */

    /* ---- Vector body (4 columns) ---- */
    /* Reload inner_count ( > 0 ) */
    movq    %r12, %rdx
    subq    %rbx, %rdx
    decq    %rdx                /* rdx = inner_count */

    /* Load accumulator: B[i][j..j+3] */
    vmovupd (%r9,%rsi,8), %ymm0

    /* A_ptr = base_A_col + i_stride_A + stride_A = A + (i+1)*stride_A + i*8 */
    leaq    (%r8,%r11,1), %rax
    addq    %r10, %rax

    /* B_ptr = rowB_i + stride_B + j*8 = B + (i+1)*stride_B + j*8 */
    leaq    (%r9,%rbp,1), %rcx
    leaq    (%rcx,%rsi,8), %rcx

    .p2align 4
.Linner_loop_vector:
    vbroadcastsd (%rax), %ymm1          /* broadcast A[k][i] */
    vmovupd (%rcx), %ymm2               /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1         /* ymm1 = A[k][i] * B[k][j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */
    addq    %r10, %rax                  /* A_ptr += stride_A */
    addq    %rbp, %rcx                  /* B_ptr += stride_B */
    decq    %rdx
    jnz     .Linner_loop_vector

    /* Scale by alpha and store */
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)

    addq    $4, %rsi                    /* j += 4 */
    jmp     .Lmiddle_loop

.Lscalar_cleanup:
    /* Handle remaining 1, 2, or 3 columns */
    .p2align 4
.Lscalar_loop:
    cmpq    %r13, %rsi
    jge     .Louter_next

    /* Reload inner_count */
    movq    %r12, %rdx
    subq    %rbx, %rdx
    decq    %rdx                /* rdx = inner_count */

    /* Load scalar accumulator B[i][j] */
    movsd   (%r9,%rsi,8), %xmm0

    /* A_ptr = base_A_col + i_stride_A + stride_A */
    leaq    (%r8,%r11,1), %rax
    addq    %r10, %rax

    /* B_ptr = rowB_i + stride_B + j*8 */
    leaq    (%r9,%rbp,1), %rcx
    leaq    (%rcx,%rsi,8), %rcx

    testq   %rdx, %rdx
    jle     .Lscalar_no_inner

    .p2align 4
.Linner_loop_scalar:
    movsd   (%rax), %xmm1               /* A[k][i] */
    movsd   (%rcx), %xmm2               /* B[k][j] */
    mulsd   %xmm2, %xmm1                /* xmm1 = A[k][i] * B[k][j] */
    addsd   %xmm1, %xmm0                /* accumulate */
    addq    %r10, %rax                  /* A_ptr += stride_A */
    addq    %rbp, %rcx                  /* B_ptr += stride_B */
    decq    %rdx
    jnz     .Linner_loop_scalar

.Lscalar_no_inner:
    mulsd   %xmm15, %xmm0               /* scale by alpha */
    movsd   %xmm0, (%r9,%rsi,8)         /* store */
    incq    %rsi                        /* j++ */
    jmp     .Lscalar_loop

.Lscale_row_only:
    /* inner_count <= 0: just scale row i by alpha */
    xorq    %rsi, %rsi                  /* j = 0 */
    .p2align 4
.Lscale_loop:
    cmpq    %r13, %rsi
    jge     .Louter_next
    movsd   (%r9,%rsi,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lscale_loop

.Louter_next:
    /* Update running pointers for next i */
    addq    $8, %r8                     /* base_A_col += 8 */
    addq    %rbp, %r9                   /* rowB_i += stride_B */
    addq    %r10, %r11                  /* i_stride_A += stride_A */
    incq    %rbx                        /* i++ */
    cmpq    %r12, %rbx
    jl      .Louter_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
