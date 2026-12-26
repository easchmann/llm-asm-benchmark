#include <asm/asm.h>

.text
.globl bicg
.type bicg, @function

bicg:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers for preservation across loops */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A (base) */
    movq    %rcx, %r15        /* r15 = s (base) */
    movq    %r8,  %rbx        /* rbx = q (base) */
    movq    %r9,  %rbp        /* rbp = p (base) */
    /* 7th argument r is on stack at [rsp + 6*8 + 8] = [rsp + 56] */
    movq    56(%rsp), %r10    /* r10 = r (base) */

    /* Precompute row stride in bytes: m * 8 */
    movq    %r12, %r9
    shlq    $3, %r9           /* r9 = m * 8 */

    /* Initialize s[0..m-1] = 0.0 using vector stores */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rdi        /* rdi = s current */
    leaq    (%r15,%r12,8), %rsi   /* rsi = s end */
init_vec_loop:
    cmpq    %rsi, %rdi
    jae     init_scalar_loop
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    jmp     init_vec_loop
init_scalar_loop:
    cmpq    %rsi, %rdi
    jae     init_done
    movq    $0, (%rdi)
    addq    $8, %rdi
    jmp     init_scalar_loop
init_done:

    /* Outer loop over i = 0..n-1 */
    xorq    %r11, %r11        /* r11 = i = 0 */
    movq    %r14, %rdi        /* rdi = A_row pointer (starts at A) */

outer_loop:
    cmpq    %r13, %r11
    jge     outer_done

    /* Load r[i] and broadcast to YMM */
    vmovsd  (%r10,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Zero accumulators: ymm2 for vector part of q[i], xmm6 for scalar remainder */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %xmm6, %xmm6, %xmm6

    /* Set up inner loop pointers */
    movq    %rdi, %rsi
    addq    %r9, %rsi         /* rsi = end of current row */
    movq    %rbp, %rdx        /* rdx = p current */
    movq    %r15, %rcx        /* rcx = s current */

    /* Vectorized inner loop (step 4) */
inner_vec_loop:
    cmpq    %rsi, %rdi
    jae     inner_vec_done

    vmovupd (%rdi), %ymm0          /* load A[i*m + j] */
    vmovupd (%rdx), %ymm3          /* load p[j] */
    vmulpd  %ymm0, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2    /* q_vec += A * p */

    vmulpd  %ymm0, %ymm1, %ymm4    /* A * r[i] */
    vmovupd (%rcx), %ymm5          /* load s[j] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)          /* store s[j] */

    addq    $32, %rdi
    addq    $32, %rdx
    addq    $32, %rcx
    jmp     inner_vec_loop

inner_vec_done:
    /* Handle remainder elements (m % 4) */
    movq    %rsi, %rax
    subq    %rdi, %rax
    shrq    $3, %rax              /* rax = remaining doubles (0..3) */
    testq   %rax, %rax
    jz      remainder_done

remainder_loop:
    vmovsd  (%rdi), %xmm0          /* A */
    vmovsd  (%rdx), %xmm3          /* p */
    vmulsd  %xmm0, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6    /* q_scalar += A * p */

    vmulsd  %xmm0, %xmm1, %xmm4    /* A * r[i] (xmm1 low 64 bits = r[i]) */
    vmovsd  (%rcx), %xmm5          /* s */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx)          /* store s */

    addq    $8, %rdi
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rax
    jnz     remainder_loop

remainder_done:
    /* Horizontal sum of ymm2 (vector q accumulator) */
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovsd  %xmm2, %xmm7           /* low 64 bits of ymm2 hold the sum */
    vaddsd  %xmm7, %xmm6, %xmm6    /* q[i] = q_vec + q_scalar */

    /* Store q[i] */
    vmovsd  %xmm6, (%rbx,%r11,8)

    /* Next row: rdi already points to start of next row (A_row + m*8) */
    incq    %r11
    jmp     outer_loop

outer_done:
    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
