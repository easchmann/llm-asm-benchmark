/* heat3d.S - 3D heat equation stencil with AVX2
 * void heat3d(long tsteps, long n, double *A, double *B)
 * Arrays are n x n x n, last index fastest.
 * Updates interior points (1..n-2) for tsteps steps.
 * Each step: B = A + 0.125*(D_i A + D_j A + D_k A) then A = B + 0.125*(D_i B + D_j B + D_k B).
 * Boundary elements are never written.
 */

.section .rodata
.align 32
CONST_0_125:
    .quad 0x3fc0000000000000      // 0.125
CONST_6_0:
    .quad 0x4018000000000000      // 6.0

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %r10            // half_steps = 2 * tsteps
    salq    $1, %r10
    movq    %rdx, %r8             // src base = A
    movq    %rcx, %r9             // dst base = B

    /* Compute strides in bytes */
    movq    %rsi, %rax
    imulq   %rsi, %rax            // n*n
    salq    $3, %rax              // *8
    movq    %rax, %r12            // stride_i_bytes = n*n*8
    movq    %rsi, %rax
    salq    $3, %rax              // n*8
    movq    %rax, %r13            // stride_j_bytes = n*8
    movq    %rsi, %r14
    subq    $2, %r14              // n_minus_2 = n-2

    /* Broadcast constants */
    vbroadcastsd CONST_0_125(%rip), %ymm8   // 0.125
    vbroadcastsd CONST_6_0(%rip), %ymm9     // 6.0

    /* Main loop over half-steps (2 per tstep) */
.L_half_loop:
    /* --- Half-step from src (%r8) to dst (%r9) --- */
    leaq    (%r8,%r12), %rsi      // src_i = src + stride_i (i=1)
    leaq    (%r9,%r12), %rdi      // dst_i = dst + stride_i
    movq    $1, %rbx              // i = 1

.L_hs_i_loop:
    pushq   %rbx                  // save i counter, free rbx for scratch

    /* j loop */
    movq    $1, %rbp              // j = 1
    leaq    (%rsi,%r13), %r11     // src_ij = src_i + stride_j (j=1)
    leaq    (%rdi,%r13), %rcx     // dst_ij = dst_i + stride_j

.L_hs_j_loop:
    /* k loop */
    leaq    8(%r11), %rax         // p_src = src_ij + 8 (k=1)
    leaq    8(%rcx), %rdx         // p_dst = dst_ij + 8

    /* Vectorized part (4 doubles per iteration) */
    movq    %r14, %r15
    shrq    $2, %r15              // vector_count = (n-2)/4
    testq   %r15, %r15
    jz      .L_hs_k_scalar

.L_hs_k_vector_loop:
    vmovupd (%rax), %ymm0                     // center
    vmovupd -8(%rax), %ymm1                   // left
    vmovupd 8(%rax), %ymm2                    // right

    movq    %rax, %rbx
    subq    %r13, %rbx
    vmovupd (%rbx), %ymm3                     // up
    movq    %rax, %rbx
    addq    %r13, %rbx
    vmovupd (%rbx), %ymm4                     // down
    movq    %rax, %rbx
    subq    %r12, %rbx
    vmovupd (%rbx), %ymm5                     // front
    movq    %rax, %rbx
    addq    %r12, %rbx
    vmovupd (%rbx), %ymm6                     // back

    vaddpd  %ymm1, %ymm2, %ymm7               // left+right
    vaddpd  %ymm3, %ymm7, %ymm7               // +up
    vaddpd  %ymm4, %ymm7, %ymm7               // +down
    vaddpd  %ymm5, %ymm7, %ymm7               // +front
    vaddpd  %ymm6, %ymm7, %ymm7               // +back

    vmulpd  %ymm9, %ymm0, %ymm10              // 6*center
    vsubpd  %ymm10, %ymm7, %ymm7              // sum - 6*center
    vmulpd  %ymm8, %ymm7, %ymm7               // *0.125
    vaddpd  %ymm0, %ymm7, %ymm7               // center + tmp

    vmovupd %ymm7, (%rdx)                     // store

    addq    $32, %rax
    addq    $32, %rdx
    decq    %r15
    jnz     .L_hs_k_vector_loop

    /* Scalar remainder (1-3 elements) */
.L_hs_k_scalar:
    movq    %r14, %r15
    andq    $3, %r15              // remainder = (n-2) & 3
    testq   %r15, %r15
    jz      .L_hs_j_next

.L_hs_k_scalar_loop:
    vmovsd  (%rax), %xmm0                     // center
    vmovsd  -8(%rax), %xmm1                   // left
    vmovsd  8(%rax), %xmm2                    // right

    movq    %rax, %rbx
    subq    %r13, %rbx
    vmovsd  (%rbx), %xmm3                     // up
    movq    %rax, %rbx
    addq    %r13, %rbx
    vmovsd  (%rbx), %xmm4                     // down
    movq    %rax, %rbx
    subq    %r12, %rbx
    vmovsd  (%rbx), %xmm5                     // front
    movq    %rax, %rbx
    addq    %r12, %rbx
    vmovsd  (%rbx), %xmm6                     // back

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7

    vmulsd  %xmm9, %xmm0, %xmm10              // 6*center
    vsubsd  %xmm10, %xmm7, %xmm7
    vmulsd  %xmm8, %xmm7, %xmm7               // *0.125
    vaddsd  %xmm0, %xmm7, %xmm7

    vmovsd  %xmm7, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    decq    %r15
    jnz     .L_hs_k_scalar_loop

    /* Next j */
.L_hs_j_next:
    addq    %r13, %r11
    addq    %r13, %rcx
    incq    %rbp
    cmpq    %r14, %rbp
    jle     .L_hs_j_loop

    /* Next i */
    popq    %rbx                  // restore i counter
    addq    %r12, %rsi
    addq    %r12, %rdi
    incq    %rbx
    cmpq    %r14, %rbx
    jle     .L_hs_i_loop

    /* --- End of half-step --- */
    xchgq   %r8, %r9              // swap src and dst
    decq    %r10
    jnz     .L_half_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
