.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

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

    /* Stack frame for locals (48 bytes) */
    subq    $48, %rsp

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    /* Half-steps = 2 * tsteps */
    salq    $1, %rdi

    /* Compute n-2, num_vectors = (n-2)>>2, remainder = (n-2)&3 */
    movq    %rsi, %rax
    subq    $2, %rax                # n-2
    movq    %rax, %r11
    shrq    $2, %r11                # num_vectors
    movq    %r11, 24(%rsp)          # store num_vectors
    andq    $3, %rax                # remainder
    movq    %rax, 32(%rsp)          # store remainder

    /* r15 = 8 * n * n (bytes per i-plane) */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15

    /* Load 0.125 into ymm15 (vector) and xmm4 (scalar) */
    vmovapd const_0_125(%rip), %ymm15
    vmovsd  const_0_125(%rip), %xmm4

/* ===== Half-step loop ===== */
half_step_loop:
    /* Re-initialize i-plane base pointers for current source/dest */
    /* src_i_base = rdx + r15 + 8*n */
    leaq    (%rdx,%r15), %rax
    leaq    (%rax,%rsi,8), %rax
    movq    %rax, 8(%rsp)           # src_i_base
    /* dst_i_base = rcx + r15 + 8*n */
    leaq    (%rcx,%r15), %rax
    leaq    (%rax,%rsi,8), %rax
    movq    %rax, 16(%rsp)          # dst_i_base

    /* i counter = n-2 */
    movq    %rsi, %r8
    subq    $2, %r8

    /* Load current i-plane base pointers */
    movq    8(%rsp), %rax           # src line pointer for (i,1,0)
    movq    16(%rsp), %r14          # dst line pointer for (i,1,0)

i_loop:
    /* j counter = n-2 */
    movq    %rsi, %r9
    subq    $2, %r9

j_loop:
    /* Set up neighbor line pointers for this (i,j) */
    movq    %rax, %rbx
    subq    %r15, %rbx              # i-1 line
    movq    %rax, %rbp
    addq    %r15, %rbp              # i+1 line
    leaq    (%rax,%rsi,-8), %r12    # j-1 line (rax - 8*n)
    leaq    (%rax,%rsi,8), %r13     # j+1 line (rax + 8*n)

    /* k index starts at 1 */
    movq    $1, %r10

    /* Vector loop: process 4 doubles per iteration */
    movq    24(%rsp), %r11          # num_vectors
    testq   %r11, %r11
    jz      scalar_k_loop

vector_k_loop:
    /* Load center (c) and six neighbors */
    vmovupd (%rax,%r10,8), %ymm0        # c
    vmovupd (%rbp,%r10,8), %ymm1        # i+1
    vmovupd (%rbx,%r10,8), %ymm2        # i-1
    vmovupd (%r13,%r10,8), %ymm3        # j+1
    vmovupd (%r12,%r10,8), %ymm4        # j-1
    vmovupd 8(%rax,%r10,8), %ymm5       # k+1
    /* k-1: use rdx as temporary for address */
    leaq    -8(%rax,%r10,8), %rdx
    vmovupd (%rdx), %ymm6               # k-1

    /* 2*c */
    vaddpd  %ymm0, %ymm0, %ymm7

    /* d_i = (i+1) + (i-1) - 2*c */
    vaddpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm7, %ymm1, %ymm1

    /* d_j = (j+1) + (j-1) - 2*c */
    vaddpd  %ymm4, %ymm3, %ymm3
    vsubpd  %ymm7, %ymm3, %ymm3

    /* d_k = (k+1) + (k-1) - 2*c */
    vaddpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm7, %ymm5, %ymm5

    /* sum = d_i + d_j + d_k */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* result = c + 0.125 * sum */
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    /* Store result */
    vmovupd %ymm0, (%r14,%r10,8)

    /* Next vector */
    addq    $4, %r10
    decq    %r11
    jnz     vector_k_loop

/* ===== Scalar loop for remainder (0..3 elements) ===== */
scalar_k_loop:
    movq    32(%rsp), %r11          # remainder
    testq   %r11, %r11
    jz      next_j

scalar_k_loop_body:
    /* Load c and neighbors (scalar) */
    movsd   (%rax,%r10,8), %xmm0            # c
    movapd  %xmm0, %xmm3
    addsd   %xmm0, %xmm3                    # 2*c in xmm3

    movsd   (%rbp,%r10,8), %xmm1            # i+1
    addsd   (%rbx,%r10,8), %xmm1            # i+1 + i-1
    subsd   %xmm3, %xmm1                    # d_i in xmm1

    movsd   (%r13,%r10,8), %xmm2            # j+1
    addsd   (%r12,%r10,8), %xmm2            # j+1 + j-1
    subsd   %xmm3, %xmm2                    # d_j in xmm2
    addsd   %xmm2, %xmm1                    # d_i + d_j in xmm1

    movsd   8(%rax,%r10,8), %xmm2           # k+1 in xmm2
    leaq    -8(%rax,%r10,8), %rdx
    movsd   (%rdx), %xmm5                   # k-1 in xmm5
    addsd   %xmm5, %xmm2                    # k+1 + k-1
    subsd   %xmm3, %xmm2                    # d_k in xmm2
    addsd   %xmm2, %xmm1                    # sum = d_i + d_j + d_k in xmm1

    mulsd   %xmm4, %xmm1                    # 0.125 * sum
    addsd   %xmm0, %xmm1                    # c + ...
    movsd   %xmm1, (%r14,%r10,8)            # store

    incq    %r10
    decq    %r11
    jnz     scalar_k_loop_body

/* ===== Next j ===== */
next_j:
    /* Advance line pointers by 8*n (next j) */
    leaq    (%rax,%rsi,8), %rax
    leaq    (%r14,%rsi,8), %r14
    decq    %r9
    jnz     j_loop

    /* Next i: update i-plane base pointers by r15 */
    addq    %r15, 8(%rsp)           # src_i_base += r15
    addq    %r15, 16(%rsp)          # dst_i_base += r15
    decq    %r8
    jnz     i_loop

/* ===== Swap src and dst for next half-step ===== */
xchgq   %rdx, %rcx
decq    %rdi
jnz     half_step_loop

/* Epilogue */
addq    $48, %rsp
popq    %r15
popq    %r14
popq    %r13
popq    %r12
popq    %rbp
popq    %rbx
vzeroupper
ret

.size heat3d, .-heat3d
