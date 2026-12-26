.section .rodata
.align 32
const_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp                 /* space for n_minus_1, src_row_start, dst_row_start, padding */

    /* Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Half-steps = 2 * tsteps */
    shlq    $1, %rdi                  /* rdi = 2 * tsteps */

    /* r15 = plane_size = 8 * n * n */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    /* r11 = end_vector = 1 + ((n-2) & -4) */
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    addq    $1, %r11

    /* n_minus_1 = n - 1 (for scalar loop bound) */
    movq    %rsi, %rax
    decq    %rax
    movq    %rax, (%rsp)              /* store n_minus_1 at [rsp] */

    /* Load constant 0.125 into ymm15 */
    vbroadcastsd const_0_125(%rip), %ymm15

    /* Half-step loop */
half_step_loop:
    /* Compute initial row start pointers for i=1, j=1:
     * src_row_start = src_base + plane_size + 8*n
     * dst_row_start = dst_base + plane_size + 8*n
     * We need 8*n: compute in %r10 */
    movq    %rsi, %r10
    shlq    $3, %r10                  /* r10 = 8*n */

    movq    %rdx, %rax                /* rax = src_base */
    addq    %r15, %rax                /* + plane_size */
    addq    %r10, %rax                /* + 8*n */
    movq    %rax, 8(%rsp)             /* store src_row_start */

    movq    %rcx, %r14                /* r14 = dst_base */
    addq    %r15, %r14                /* + plane_size */
    addq    %r10, %r14                /* + 8*n */
    movq    %r14, 16(%rsp)            /* store dst_row_start */

    /* i loop: i from 1 to n-2 */
    movq    $1, %r8                   /* i = 1 */
i_loop:
    cmpq    (%rsp), %r8               /* compare i with n-1 */
    jge     i_loop_end

    /* Load current row start into rax (src_line) and r14 (dst_line) for j=1 */
    movq    8(%rsp), %rax
    movq    16(%rsp), %r14

    /* j loop: j from 1 to n-2 */
    movq    $1, %r9                   /* j = 1 */
j_loop:
    cmpq    (%rsp), %r9               /* compare j with n-1 */
    jge     j_loop_end

    /* Set up neighbor line pointers using rax (src_line) and 8*n (r10) */
    movq    %rsi, %r10
    shlq    $3, %r10                  /* r10 = 8*n */

    movq    %rax, %rbx
    subq    %r15, %rbx                /* rbx = i-1 line */
    movq    %rax, %rbp
    addq    %r15, %rbp                /* rbp = i+1 line */
    movq    %rax, %r12
    subq    %r10, %r12                /* r12 = j-1 line */
    movq    %rax, %r13
    addq    %r10, %r13                /* r13 = j+1 line */

    /* Vectorized k loop: k from 1 to end_vector-1, step 4 */
    movq    $1, %r10                  /* k = 1 */
k_vec_loop:
    cmpq    %r11, %r10
    jge     k_scalar_loop

    /* Load center c = A[i,j,k:k+3] */
    vmovupd (%rax,%r10,8), %ymm0
    /* 2*c */
    vaddpd  %ymm0, %ymm0, %ymm4

    /* d_i = A[i+1,j,k:k+3] + A[i-1,j,k:k+3] - 2*c */
    vmovupd (%rbp,%r10,8), %ymm1
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1

    /* d_j = A[i,j+1,k:k+3] + A[i,j-1,k:k+3] - 2*c */
    vmovupd (%r13,%r10,8), %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2
    vsubpd  %ymm4, %ymm2, %ymm2

    /* d_k = A[i,j,k+1:k+4] + A[i,j,k-1:k+2] - 2*c */
    vmovupd 8(%rax,%r10,8), %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3
    vsubpd  %ymm4, %ymm3, %ymm3

    /* sum = d_i + d_j + d_k */
    vaddpd  %ymm1, %ymm2, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5

    /* 0.125 * sum */
    vmulpd  %ymm15, %ymm5, %ymm5

    /* result = c + 0.125*sum */
    vaddpd  %ymm0, %ymm5, %ymm5

    /* Store to B */
    vmovupd %ymm5, (%r14,%r10,8)

    addq    $4, %r10
    jmp     k_vec_loop

/* Scalar k loop: k from current r10 to n-2 */
k_scalar_loop:
    cmpq    (%rsp), %r10              /* compare k with n-1 */
    jge     k_loop_end

    /* Load c */
    movsd   (%rax,%r10,8), %xmm1
    movsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm0              /* xmm0 = 2*c */

    /* d_i */
    movsd   (%rbp,%r10,8), %xmm2
    addsd   (%rbx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2

    /* d_j */
    movsd   (%r13,%r10,8), %xmm3
    addsd   (%r12,%r10,8), %xmm3
    subsd   %xmm0, %xmm3

    /* d_k */
    movsd   8(%rax,%r10,8), %xmm4
    addsd   -8(%rax,%r10,8), %xmm4
    subsd   %xmm0, %xmm4

    /* sum = d_i + d_j + d_k */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2

    /* 0.125 * sum */
    mulsd   const_0_125(%rip), %xmm2

    /* result = c + 0.125*sum */
    addsd   %xmm1, %xmm2

    /* Store */
    movsd   %xmm2, (%r14,%r10,8)

    incq    %r10
    jmp     k_scalar_loop

k_loop_end:
    /* Advance to next j: add 8*n to src_line and dst_line */
    movq    %rsi, %r10
    shlq    $3, %r10                  /* r10 = 8*n */
    addq    %r10, %rax
    addq    %r10, %r14
    incq    %r9
    jmp     j_loop

j_loop_end:
    /* Advance to next i: update row start pointers by adding plane_size */
    movq    8(%rsp), %rax
    addq    %r15, %rax
    movq    %rax, 8(%rsp)             /* new src_row_start */
    movq    16(%rsp), %r14
    addq    %r15, %r14
    movq    %r14, 16(%rsp)            /* new dst_row_start */
    incq    %r8
    jmp     i_loop

i_loop_end:
    /* Swap src_base and dst_base for next half-step */
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     half_step_loop

    /* Epilogue */
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
