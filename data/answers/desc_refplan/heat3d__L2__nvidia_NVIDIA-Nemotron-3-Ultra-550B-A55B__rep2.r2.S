.file "heat3d.S"
.text
.globl heat3d
.type heat3d, @function
.section .rodata
.align 32
const_0_125:
    .long 0x3fc00000, 0x3fc00000, 0x3fc00000, 0x3fc00000
    .long 0x3fc00000, 0x3fc00000, 0x3fc00000, 0x3fc00000
.text

heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate 16 bytes on stack for n_minus_1 and vector_limit */
    subq    $16, %rsp

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Convert tsteps to half-steps counter */
    shlq    $1, %rdi                /* rdi = 2 * tsteps */

    /* Compute constants: n_minus_1 = n-1, vector_limit = 1 + ((n-2) & -4) */
    movq    %rsi, %rax
    decq    %rax                    /* n-1 */
    movq    %rax, (%rsp)            /* store n_minus_1 at 0(%rsp) */
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax                /* vector_limit */
    movq    %rax, 8(%rsp)           /* store vector_limit at 8(%rsp) */

    /* r15 = 8 * n * n (bytes per i-plane) */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    imulq   $8, %r15

    /* Load 0.125 into ymm15 */
    vbroadcastsd const_0_125(%rip), %ymm15

    /* Half-step loop */
.half_step_loop:
    /* rdx = source, rcx = destination */
    /* i loop: i from 1 to n-2 */
    movq    (%rsp), %r11            /* n_minus_1 */
    movq    $1, %r8                 /* i = 1 */
.i_loop:
    /* j loop: j from 1 to n-2 */
    movq    $1, %r9                 /* j = 1 */
.j_loop:
    /* Compute base offset for (i, j): (i*n + j)*n * 8 */
    /* rax = source + 8 * ((i*n + j)*n) */
    movq    %rsi, %rax              /* n */
    imulq   %r8, %rax               /* i * n */
    addq    %r9, %rax               /* i*n + j */
    imulq   %rsi, %rax              /* (i*n + j) * n */
    shlq    $3, %rax                /* *8 */
    addq    %rdx, %rax              /* source line pointer (center) */

    /* r14 = destination line pointer */
    movq    %rax, %r14
    subq    %rdx, %r14              /* offset from source */
    addq    %rcx, %r14              /* destination line pointer */

    /* rbx = line i-1 (source - r15) */
    movq    %rax, %rbx
    subq    %r15, %rbx

    /* rbp = line i+1 (source + r15) */
    movq    %rax, %rbp
    addq    %r15, %rbp

    /* r12 = line j-1 (source - 8*n) */
    movq    %rax, %r12
    movq    %rsi, %r10
    shlq    $3, %r10                /* 8*n */
    subq    %r10, %r12

    /* r13 = line j+1 (source + 8*n) */
    movq    %rax, %r13
    addq    %r10, %r13

    /* k loop: vector part */
    movq    8(%rsp), %r11           /* vector_limit */
    movq    $1, %r10                /* k = 1 */
.vector_k_loop:
    cmpq    %r11, %r10
    jge     .scalar_k_loop

    /* Load center line at k (4 doubles) */
    vmovupd (%rax,%r10,8), %ymm0    /* c = center[k:k+3] */
    /* d_i = (i+1) - 2*c + (i-1) */
    vmovupd (%rbp,%r10,8), %ymm1    /* i+1 */
    vaddpd  %ymm0, %ymm0, %ymm2     /* 2*c */
    vsubpd  %ymm2, %ymm1, %ymm1     /* (i+1) - 2*c */
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1  /* + (i-1) */

    /* d_j = (j+1) - 2*c + (j-1) */
    vmovupd (%r13,%r10,8), %ymm2    /* j+1 */
    vsubpd  %ymm0, %ymm2, %ymm2     /* (j+1) - c */
    vsubpd  %ymm0, %ymm2, %ymm2     /* (j+1) - 2*c */
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2  /* + (j-1) */

    /* d_k = (k+1) - 2*c + (k-1) */
    vmovupd 8(%rax,%r10,8), %ymm3   /* k+1 */
    vsubpd  %ymm0, %ymm3, %ymm3     /* (k+1) - c */
    vsubpd  %ymm0, %ymm3, %ymm3     /* (k+1) - 2*c */
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3 /* + (k-1) */

    /* sum = d_i + d_j + d_k */
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4

    /* result = c + 0.125 * sum */
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm0, %ymm4, %ymm4

    /* Store to destination */
    vmovupd %ymm4, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .vector_k_loop

.scalar_k_loop:
    /* Scalar remainder: k from current r10 to n-2 */
    movq    (%rsp), %r11            /* n_minus_1 */
    cmpq    %r11, %r10
    jge     .next_j                 /* k >= n-1? (interior up to n-2) */

.scalar_loop:
    /* Load center */
    vmovsd  (%rax,%r10,8), %xmm0
    /* d_i */
    vmovsd  (%rbp,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm0, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rbx,%r10,8), %xmm1, %xmm1
    /* d_j */
    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r12,%r10,8), %xmm2, %xmm2
    /* d_k */
    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3
    /* sum */
    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    /* result */
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    /* store */
    vmovsd  %xmm4, (%r14,%r10,8)

    incq    %r10
    cmpq    %r11, %r10
    jl      .scalar_loop

.next_j:
    /* Increment j, loop while j < n-1 */
    movq    (%rsp), %r10            /* n_minus_1 */
    incq    %r9
    cmpq    %r10, %r9
    jl      .j_loop

    /* Increment i, loop while i < n-1 */
    movq    (%rsp), %r10            /* n_minus_1 */
    incq    %r8
    cmpq    %r10, %r8
    jl      .i_loop

    /* Half-step done, swap source and destination */
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .half_step_loop

    /* Restore stack and registers */
    addq    $16, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
