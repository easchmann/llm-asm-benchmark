#include <sys/asm.h>

.text
.globl syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx        /* n */
    movq    %rsi, %rbp        /* m */
    movq    %rdx, %r14        /* C base */
    movq    %rcx, %r15        /* A base */

    /* Compute strides in bytes: stride_C = n*8, stride_A = m*8 */
    movq    %rbx, %rax
    imulq   $8, %rax
    movq    %rax, %r8         /* stride_C */
    movq    %rbp, %rax
    imulq   $8, %rax
    movq    %rax, %r9         /* stride_A */

    /* Outer loop over i (0 .. n-1) */
    xorq    %r12, %r12        /* i = 0 */
.L_loop_i:
    cmpq    %rbx, %r12
    jge     .L_end_i

    /* C_i = C_base + i * stride_C */
    movq    %r12, %rax
    imulq   %r8, %rax
    movq    %r14, %r10
    addq    %rax, %r10        /* r10 = C_i */

    /* A_i = A_base + i * stride_A */
    movq    %r12, %rax
    imulq   %r9, %rax
    movq    %r15, %r11
    addq    %rax, %r11        /* r11 = A_i */

    /* Middle loop over j (0 .. i) */
    xorq    %r13, %r13        /* j = 0 */
.L_loop_j:
    cmpq    %r12, %r13
    jg      .L_end_j          /* j > i -> exit middle loop */

    /* A_j = A_base + j * stride_A */
    movq    %r13, %rax
    imulq   %r9, %rax
    movq    %r15, %rdx
    addq    %rax, %rdx        /* rdx = A_j */

    /* Load C[i][j] */
    vmovsd  (%r10,%r13,8), %xmm7

    /* Scale by beta: C[i][j] *= beta */
    vmulsd  %xmm1, %xmm7, %xmm7

    /* Initialize dot product accumulator to 0 */
    vxorpd  %xmm5, %xmm5, %xmm5

    /* Vectorized inner loop over k (step 4) */
    movq    %rbp, %rax
    shrq    $2, %rax          /* m / 4 */
    movq    %rax, %rcx        /* vec_count */
    xorq    %rsi, %rsi        /* k = 0 (element index) */
    testq   %rcx, %rcx
    jz      .L_scalar_k

.L_vector_k:
    /* Load 4 doubles from A_i and A_j */
    vmovupd (%r11,%rsi,8), %ymm2
    vmovupd (%rdx,%rsi,8), %ymm3

    /* Multiply pairs */
    vmulpd  %ymm3, %ymm2, %ymm4

    /* Horizontal reduction of ymm4 (4 products) to scalar and accumulate */
    vextractf128 $1, %ymm4, %xmm6   /* high 128 bits */
    vaddpd       %xmm6, %xmm4, %xmm4 /* pairwise sums */
    vhaddpd      %xmm4, %xmm4, %xmm4 /* total sum in both lanes */
    vaddsd       %xmm4, %xmm5, %xmm5 /* accumulate */

    addq    $4, %rsi          /* k += 4 */
    decq    %rcx
    jnz     .L_vector_k

    /* Scalar remainder loop for k = 4*vec_count .. m-1 */
.L_scalar_k:
    cmpq    %rbp, %rsi
    jge     .L_end_k

    vmovsd  (%r11,%rsi,8), %xmm2
    vmovsd  (%rdx,%rsi,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %rsi
    jmp     .L_scalar_k

.L_end_k:
    /* Multiply dot product by alpha */
    vmulsd  %xmm0, %xmm5, %xmm5

    /* Accumulate into C[i][j] */
    vaddsd  %xmm5, %xmm7, %xmm7

    /* Store back to C[i][j] */
    vmovsd  %xmm7, (%r10,%r13,8)

    /* Next j */
    incq    %r13
    jmp     .L_loop_j

.L_end_j:
    /* Next i */
    incq    %r12
    jmp     .L_loop_i

.L_end_i:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
