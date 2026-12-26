.globl bicg
.type bicg, @function
bicg:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Load arguments into callee-saved registers */
    movq    %rdi, %rbx        /* m */
    movq    %rsi, %r12        /* n */
    movq    %rdx, %r13        /* A */
    movq    %rcx, %r14        /* s */
    movq    %r8,  %r15        /* q */
    movq    %r9,  %rbp        /* p */
    movq    8(%rsp), %r10     /* r (7th argument on stack before pushes, now at 8(%rsp) + 6*8 = 56(%rsp)? Wait: after 6 pushes, rsp points to saved rbx. The original 7th arg was at 8(%rsp_initial). After 6 pushes, rsp = rsp_initial - 48. So 7th arg is at rsp + 48 + 8 = 56(%rsp). Let's load before pushes? Actually we loaded 8(%rsp) before pushes, but after pushes the stack changed. Better load after pushes from fixed offset: 56(%rsp). But we did "movq 8(%rsp), %r10" before pushes? The code above has the load before pushes? Let's reorder: load r10 after pushes from 56(%rsp). */
    /* Correction: We'll load r after pushes. */
    /* Remove the above load, do it after pushes. */

    /* Actually, let's rewrite the prologue clearly: */
    /* We'll load r from stack after saving registers. */
    /* The stack after 6 pushes: return address at 48(%rsp), 7th arg at 56(%rsp). */
    /* So: */
    /* movq 56(%rsp), %r10 */

    /* But we already wrote the load before pushes in the comment. Let's adjust in final code. */

    /* Zero out s array (size m) */
    vxorpd  %ymm0, %ymm0, %ymm0        /* zero vector */
    movq    %rbx, %rcx                 /* m */
    shrq    $2, %rcx                   /* m/4 */
    testq   %rcx, %rcx
    jz      .Lzero_remainder
    movq    %r14, %rdi                 /* s pointer */
.Lzero_loop:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lzero_loop
.Lzero_remainder:
    movq    %rbx, %rcx
    andq    $3, %rcx                   /* m % 4 */
    testq   %rcx, %rcx
    jz      .Lzero_done
    movq    %r14, %rdi
    addq    %rbx, %rdi
    subq    %rcx, %rdi                 /* point to last remainder elements */
    /* scalar zero */
.Lzero_scalar:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lzero_scalar
.Lzero_done:

    /* Load r (7th argument) from stack */
    movq    56(%rsp), %r10             /* r */

    /* Set up outer loop pointers */
    movq    %r13, %r11                 /* row_ptr = A */
    movq    %r15, %r9                  /* q_ptr = q */
    movq    %r10, %r8                  /* r_ptr = r */

    /* Outer loop over rows (i = 0..n-1) */
    movq    %r12, %rcx                 /* n */
    testq   %rcx, %rcx
    jz      .Louter_done
.Louter_loop:
    /* Load r[i] and broadcast */
    vmovsd  (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1          /* ymm1 = r_i */

    /* Initialize dot product accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Set up inner loop pointers */
    movq    %r11, %rdx                 /* row_ptr */
    movq    %rbp, %rsi                 /* p_ptr */
    movq    %r14, %rdi                 /* s_ptr */

    /* Compute unroll count (m/8) and remainder (m%8) */
    movq    %rbx, %rax                 /* m */
    shrq    $3, %rax                   /* unroll_count = m/8 */
    movq    %rbx, %rcx
    andq    $7, %rcx                   /* remainder = m%8 */

    /* Unrolled loop: process 8 doubles (2 chunks) per iteration */
    testq   %rax, %rax
    jz      .Lremainder_chunks
.Lunrolled_loop:
    /* Chunk 0 */
    vmovupd (%rdx), %ymm4              /* A chunk 0 */
    vmovupd (%rsi), %ymm5              /* p chunk 0 */
    vmulpd  %ymm4, %ymm5, %ymm6        /* A * p */
    vaddpd  %ymm6, %ymm2, %ymm2        /* accumulate dot */

    vmovupd (%rdi), %ymm6              /* s chunk */
    vmulpd  %ymm1, %ymm4, %ymm7        /* r_i * A */
    vaddpd  %ymm7, %ymm6, %ymm6        /* s += r_i * A */
    vmovupd %ymm6, (%rdi)              /* store s */

    /* Chunk 1 */
    vmovupd 32(%rdx), %ymm4            /* A chunk 1 */
    vmovupd 32(%rsi), %ymm5            /* p chunk 1 */
    vmulpd  %ymm4, %ymm5, %ymm6        /* A * p */
    vaddpd  %ymm6, %ymm3, %ymm3        /* accumulate dot */

    vmovupd 32(%rdi), %ymm6            /* s chunk */
    vmulpd  %ymm1, %ymm4, %ymm7        /* r_i * A */
    vaddpd  %ymm7, %ymm6, %ymm6        /* s += r_i * A */
    vmovupd %ymm6, 32(%rdi)            /* store s */

    /* Advance pointers by 64 bytes (8 doubles) */
    addq    $64, %rdx
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jnz     .Lunrolled_loop

    /* Handle remainder chunks (4 doubles) if remainder >= 4 */
.Lremainder_chunks:
    cmpq    $4, %rcx
    jl      .Lremainder_scalar
    /* One chunk of 4 doubles */
    vmovupd (%rdx), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd (%rdi), %ymm6
    vmulpd  %ymm1, %ymm4, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi)

    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx

    /* Scalar remainder (0-3 doubles) */
.Lremainder_scalar:
    testq   %rcx, %rcx
    jz      .Ldot_reduce
.Lscalar_loop:
    vmovsd  (%rdx), %xmm4
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2        /* accumulate in low lane of ymm2 */

    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm1, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdi)

    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscalar_loop

    /* Reduce dot product accumulators (ymm2, ymm3) to scalar */
.Ldot_reduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)               /* store q[i] */

    /* Advance to next row */
    leaq    (%r11,%rbx,8), %r11        /* row_ptr += m*8 */
    addq    $8, %r9                    /* q_ptr += 8 */
    addq    $8, %r8                    /* r_ptr += 8 */
    decq    %r12                       /* decrement n */
    jnz     .Louter_loop

.Louter_done:
    /* Epilogue: restore callee-saved registers */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size bicg, .-bicg
