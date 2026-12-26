/* mvt.S - AVX2 implementation of the MVT kernel */
#include <asm/asm.h>

.section .text
.balign 32
.globl mvt
.type mvt, @function

mvt:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers and copy arguments
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = x1 */
    movq    %rdx, %r14        /* r14 = x2 */
    movq    %rcx, %r15        /* r15 = y_1 */
    movq    %r8,  %rbx        /* rbx = y_2 */
    movq    %r9,  %rbp        /* rbp = A */

    /* ------------------------------------------------------------
     * First double loop: x1[i] += sum_j A[i*n+j] * y_1[j]
     * ------------------------------------------------------------ */
    xorq    %rdi, %rdi        /* i = 0 */
.L_outer1:
    cmpq    %r12, %rdi
    jge     .L_outer1_done

    /* Load x1[i] into scalar accumulator xmm0 */
    vmovsd  (%r13,%rdi,8), %xmm0

    /* Zero vector accumulator ymm1 */
    vxorpd  %ymm1, %ymm1, %ymm1

    /* Compute base address of row i of A: rdx = A + i*n*8 */
    movq    %rdi, %rax
    imulq   %r12, %rax        /* rax = i * n */
    leaq    (%rbp,%rax,8), %rdx   /* rdx = A + i*n*8 */

    /* Vectorized inner loop: j in steps of 4 */
    movq    %r12, %rcx
    shrq    $2, %rcx          /* rcx = n_vec = n / 4 */
    xorq    %rsi, %rsi        /* j = 0 */
    testq   %rcx, %rcx
    jz      .L_vec1_done

.L_vec1_loop:
    /* Load 4 doubles from A[i*n + j] */
    vmovupd (%rdx,%rsi,8), %ymm2
    /* Load 4 doubles from y_1[j] */
    vmovupd (%r15,%rsi,8), %ymm3
    /* Multiply: ymm2 = A * y_1 */
    vmulpd  %ymm3, %ymm2, %ymm2
    /* Accumulate: ymm1 += ymm2 */
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $4, %rsi
    decq    %rcx
    jnz     .L_vec1_loop

.L_vec1_done:
    /* Remainder loop for j = n_vec*4 .. n-1 */
    movq    %r12, %rcx
    andq    $3, %rcx          /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .L_rem1_done

.L_rem1_loop:
    vmovsd  (%rdx,%rsi,8), %xmm2      /* A element */
    vmulsd  (%r15,%rsi,8), %xmm2, %xmm2  /* * y_1 element */
    vaddsd  %xmm2, %xmm0, %xmm0       /* scalar accumulate */
    incq    %rsi
    decq    %rcx
    jnz     .L_rem1_loop

.L_rem1_done:
    /* Horizontal sum of ymm1 (4 partial sums) and add to xmm0 */
    vextractf128 $1, %ymm1, %xmm2     /* high 128 bits */
    vaddpd  %xmm2, %xmm1, %xmm1       /* add high to low */
    vhaddpd %xmm1, %xmm1, %xmm1       /* horizontal add: xmm1[0] = sum0+sum1, xmm1[1] = sum2+sum3 */
    vaddsd  %xmm1, %xmm0, %xmm0       /* add total vector sum to scalar */

    /* Store result to x1[i] */
    vmovsd  %xmm0, (%r13,%rdi,8)

    incq    %rdi
    jmp     .L_outer1

.L_outer1_done:

    /* ------------------------------------------------------------
     * Second double loop: x2[i] += sum_j A[j*n+i] * y_2[j]
     * Loops swapped for contiguous access: outer j, inner i
     * ------------------------------------------------------------ */
    xorq    %rdi, %rdi        /* j = 0 */
.L_outer2:
    cmpq    %r12, %rdi
    jge     .L_outer2_done

    /* Broadcast y_2[j] to all lanes of ymm0 */
    vbroadcastsd (%rbx,%rdi,8), %ymm0

    /* Compute base address of row j of A: rdx = A + j*n*8 */
    movq    %rdi, %rax
    imulq   %r12, %rax        /* rax = j * n */
    leaq    (%rbp,%rax,8), %rdx   /* rdx = A + j*n*8 */

    /* Vectorized inner loop: i in steps of 4 */
    movq    %r12, %rcx
    shrq    $2, %rcx          /* rcx = n_vec = n / 4 */
    xorq    %rsi, %rsi        /* i = 0 */
    testq   %rcx, %rcx
    jz      .L_vec2_done

.L_vec2_loop:
    /* Load x2[i:i+3] */
    vmovupd (%r14,%rsi,8), %ymm1
    /* Load A[j*n + i : j*n + i+3] */
    vmovupd (%rdx,%rsi,8), %ymm2
    /* Scale by y_2[j]: ymm2 = ymm2 * ymm0 */
    vmulpd  %ymm0, %ymm2, %ymm2
    /* Accumulate: ymm1 += ymm2 */
    vaddpd  %ymm2, %ymm1, %ymm1
    /* Store back to x2[i:i+3] */
    vmovupd %ymm1, (%r14,%rsi,8)

    addq    $4, %rsi
    decq    %rcx
    jnz     .L_vec2_loop

.L_vec2_done:
    /* Remainder loop for i = n_vec*4 .. n-1 */
    movq    %r12, %rcx
    andq    $3, %rcx          /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .L_rem2_done

.L_rem2_loop:
    vmovsd  (%r14,%rsi,8), %xmm1          /* x2 element */
    vmovsd  (%rdx,%rsi,8), %xmm2          /* A element */
    vmulsd  %xmm0, %xmm2, %xmm2           /* * y_2[j] (low lane of ymm0) */
    vaddsd  %xmm2, %xmm1, %xmm1           /* accumulate */
    vmovsd  %xmm1, (%r14,%rsi,8)          /* store back */
    incq    %rsi
    decq    %rcx
    jnz     .L_rem2_loop

.L_rem2_done:
    incq    %rdi
    jmp     .L_outer2

.L_outer2_done:

    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
