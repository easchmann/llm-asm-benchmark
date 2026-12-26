#include <asm.h>

.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.align 16
.global heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load constant 0.125 into ymm15 */
    vmovapd const_0_125(%rip), %ymm15

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */

    /* Total half-steps = 2 * tsteps */
    salq    $1, %rdi                /* rdi = 2*tsteps */

    /* r15 = 8 * n * n (bytes per i-plane) */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15                /* 8 * n * n */

    /* r11 = 1 + ((n - 2) & -4)  -> vector loop limit for k */
    movq    %rsi, %r11
    subq    $2, %r11                /* n-2 */
    andq    $-4, %r11               /* round down to multiple of 4 */
    addq    $1, %r11                /* 1 + ... */

    /* Precompute 8*n (bytes per j-line) in r14 (temporarily, will be reused) */
    movq    %rsi, %r14
    salq    $3, %r14                /* 8*n */

half_step_loop:
    /* Loop over i = 1 .. n-2 */
    movq    $1, %r8                 /* i = 1 */
    movq    %rsi, %rax
    subq    $1, %rax                /* n-1 */
i_loop:
    cmpq    %rax, %r8
    jge     i_loop_end

    /* Loop over j = 1 .. n-2 */
    movq    $1, %r9                 /* j = 1 */
    movq    %rsi, %rbx
    subq    $1, %rbx                /* n-1 */
j_loop:
    cmpq    %rbx, %r9
    jge     j_loop_end

    /* Compute base pointer for line (i, j, 0) in source array (rdx) */
    /* rax = rdx + 8 * ((i*n + j)*n) */
    movq    %r8, %rax
    imulq   %rsi, %rax              /* i*n */
    addq    %r9, %rax               /* i*n + j */
    imulq   %rsi, %rax              /* (i*n + j)*n */
    salq    $3, %rax                /* *8 */
    addq    %rdx, %rax              /* source line pointer */

    /* r14 = destination line pointer (same offset in rcx) */
    leaq    (%rcx, %rax), %r14      /* dest = rcx + same offset */

    /* rbx = line i-1 (source) */
    leaq    (%rax, %r15, -1), %rbx  /* rax - r15 */

    /* rbp = line i+1 (source) */
    leaq    (%rax, %r15), %rbp      /* rax + r15 */

    /* r12 = line j-1 (source) */
    leaq    (%rax, %r14, -1), %r12  /* rax - 8*n */

    /* r13 = line j+1 (source) */
    leaq    (%rax, %r14), %r13      /* rax + 8*n */

    /* Vector loop over k */
    movq    $1, %r10                /* k = 1 */
vector_k_loop:
    cmpq    %r11, %r10
    jge     scalar_k_loop

    /* Load center (c) at k */
    vmovupd (%rax, %r10, 8), %ymm0

    /* d_i = (i+1) - 2*c + (i-1) */
    vmovupd (%rbp, %r10, 8), %ymm1
    vaddpd  %ymm0, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rbx, %r10, 8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1

    /* d_j = (j+1) - 2*c + (j-1) */
    vmovupd (%r13, %r10, 8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmovupd (%r12, %r10, 8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2

    /* d_k = (k+1) - 2*c + (k-1) */
    vmovupd 8(%rax, %r10, 8), %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vmovupd -8(%rax, %r10, 8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3

    /* result = c + d_i + d_j + d_k */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r10, 8)

    addq    $4, %r10
    jmp     vector_k_loop

scalar_k_loop:
    /* Scalar loop for remaining k: while k < n-1 */
    movq    %rsi, %rax
    subq    $1, %rax                /* n-1 */
scalar_k_loop_cond:
    cmpq    %rax, %r10
    jge     scalar_k_loop_end

    /* Load center */
    vmovsd  (%r14, %r10, 8), %xmm0  /* actually source center at (%rax, %r10, 8) */
    /* Wait: we need center from source (rax). The plan says rax points at source line. */
    /* Let's fix: center is at (%rax, %r10, 8) */
    vmovsd  (%rax, %r10, 8), %xmm0

    /* d_i */
    vmovsd  (%rbp, %r10, 8), %xmm1
    vaddsd  %xmm0, %xmm0, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rbx, %r10, 8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1

    /* d_j */
    vmovsd  (%r13, %r10, 8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r12, %r10, 8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    /* d_k */
    vmovsd  8(%rax, %r10, 8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vmovsd  -8(%rax, %r10, 8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3

    /* result */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r10, 8)

    incq    %r10
    jmp     scalar_k_loop_cond

scalar_k_loop_end:

    /* Next j */
    incq    %r9
    jmp     j_loop

j_loop_end:

    /* Next i */
    incq    %r8
    jmp     i_loop

i_loop_end:

    /* Swap source and destination */
    xchgq   %rdx, %rcx

    /* Decrement half-step counter and loop */
    decq    %rdi
    jnz     half_step_loop

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
