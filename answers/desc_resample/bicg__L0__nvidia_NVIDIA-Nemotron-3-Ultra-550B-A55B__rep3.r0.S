/* bicg.S - x86-64 AVX2 implementation of bicg kernel */
/* System V AMD64 ABI, AT&T syntax */

#include <stddef.h>

.text
.global bicg
.type bicg, @function
bicg:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers */
    movq    %rdi, %rbx        /* m */
    movq    %rsi, %r12        /* n (save before overwriting rsi) */
    movq    %rdx, %r13        /* A */
    movq    %rcx, %r14        /* s */
    movq    %r8,  %r15        /* q */
    movq    %r9,  %rbp        /* p */
    /* 7th argument (r) is at 56(%rsp) after 6 pushes */
    movq    56(%rsp), %rsi    /* r */

    /* Zero s array (length m) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %rdi        /* s pointer */
    movq    %rbx, %rax        /* m */
    shrq    $2, %rax          /* number of 4-double chunks */
    testq   %rax, %rax
    jz      zero_s_rem
zero_s_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     zero_s_vec
zero_s_rem:
    movq    %rbx, %rax
    andq    $3, %rax          /* remaining elements (0-3) */
    testq   %rax, %rax
    jz      zero_s_done
    xorq    %rax, %rax        /* rax = 0 for stosq */
    movq    %rbx, %rcx
    andq    $3, %rcx
    rep stosq                 /* store 8-byte zeros */
zero_s_done:

    /* Outer loop over i = 0 .. n-1 */
    testq   %r12, %r12
    jz      end_function

outer_loop:
    /* q[i] = 0.0 (scalar accumulator in xmm5) */
    vxorpd  %xmm5, %xmm5, %xmm5

    /* Load r[i] and broadcast to ymm3 */
    vmovsd  (%rsi), %xmm6
    vbroadcastsd %xmm6, %ymm3

    /* Set up inner loop pointers */
    movq    %r13, %rdi        /* A_ptr = current row start */
    movq    %rbp, %r8         /* p_ptr = p base */
    movq    %r14, %r9         /* s_ptr = s base */

    /* Vectorized inner loop (step 4) */
    movq    %rbx, %rax        /* m */
    shrq    $2, %rax          /* vector iterations */
    testq   %rax, %rax
    jz      inner_scalar

inner_vector_loop:
    /* Load A, p, s vectors */
    vmovupd (%rdi), %ymm0     /* A */
    vmovupd (%r8),  %ymm1     /* p */
    vmovupd (%r9),  %ymm2     /* s */

    /* s += r_i * A */
    vmulpd  %ymm0, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r9)

    /* q_i += A * p (horizontal sum) */
    vmulpd  %ymm0, %ymm1, %ymm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

    /* Advance pointers */
    addq    $32, %rdi
    addq    $32, %r8
    addq    $32, %r9
    decq    %rax
    jnz     inner_vector_loop

inner_scalar:
    /* Handle remaining 0-3 elements */
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      store_q

scalar_loop:
    vmovsd  (%rdi), %xmm0     /* A */
    vmovsd  (%r8),  %xmm1     /* p */
    vmovsd  (%r9),  %xmm2     /* s */

    /* s += r_i * A */
    vmulsd  %xmm0, %xmm6, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    /* q_i += A * p */
    vmulsd  %xmm0, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

    addq    $8, %rdi
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     scalar_loop

store_q:
    /* Store q[i] */
    vmovsd  %xmm5, (%r15)

    /* Advance outer loop pointers */
    addq    $8, %rsi          /* r */
    leaq    (%r13,%rbx,8), %r13  /* A += m*8 (next row) */
    addq    $8, %r15          /* q */

    decq    %r12
    jnz     outer_loop

end_function:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
