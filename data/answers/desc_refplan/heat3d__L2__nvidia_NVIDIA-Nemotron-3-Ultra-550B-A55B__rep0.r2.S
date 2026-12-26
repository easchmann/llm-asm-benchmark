.section .rodata
.align 32
const_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* half-steps = 2 * tsteps */
    addq    %rdi, %rdi

    /* r15 = plane stride = 8 * n * n */
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    /* r11 = vector loop end = 1 + ((n-2) & -4) */
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11

    /* ymm15 = 0.125 broadcast */
    vbroadcastsd const_0_125(%rip), %ymm15

half_step_loop:
    /* i loop: i = 1 .. n-2 */
    movq    $1, %r8
i_loop:
    movq    %rsi, %rax
    subq    $2, %rax            /* rax = n-2 */
    cmpq    %rax, %r8
    jg      i_loop_end

    /* base pointers for this i (j=0) */
    /* rax = src + i * plane_stride */
    movq    %rdx, %rax
    movq    %r8, %rbx
    imulq   %r15, %rbx
    addq    %rbx, %rax

    /* r14 = dst + i * plane_stride */
    movq    %rcx, %r14
    addq    %rbx, %r14

    /* rbx = line i-1 */
    movq    %rax, %rbx
    subq    %r15, %rbx

    /* rbp = line i+1 */
    movq    %rax, %rbp
    addq    %r15, %rbp

    /* j loop: j = 1 .. n-2 */
    movq    $1, %r9
    /* advance to j=1 */
    leaq    (%rax,%rsi,8), %rax
    leaq    (%r14,%rsi,8), %r14
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%rbp,%rsi,8), %rbp

j_loop:
    movq    %rsi, %r10
    subq    $2, %r10            /* r10 = n-2 */
    cmpq    %r10, %r9
    jg      j_loop_end

    /* compute line stride = 8*n in r10, then j-1 and j+1 lines */
    movq    %rsi, %r10
    shlq    $3, %r10            /* r10 = 8*n */
    movq    %rax, %r12
    subq    %r10, %r12          /* r12 = j-1 line */
    movq    %rax, %r13
    addq    %r10, %r13          /* r13 = j+1 line */

    /* k vector loop: k = 1, 5, 9 ... while k < r11 */
    movq    $1, %r10            /* k = 1 */
k_vector_loop:
    cmpq    %r11, %r10
    jge     k_scalar_setup

    /* Load 4 doubles each from the six lines */
    vmovupd (%rax,%r10,8), %ymm0          /* center */
    vmovupd (%rbx,%r10,8), %ymm1          /* i-1 */
    vmovupd (%rbp,%r10,8), %ymm2          /* i+1 */
    vmovupd (%r12,%r10,8), %ymm3          /* j-1 */
    vmovupd (%r13,%r10,8), %ymm4          /* j+1 */

    /* D_i = i+1 - 2*center + i-1 */
    vaddpd  %ymm2, %ymm1, %ymm1           /* i-1 + i+1 */
    vaddpd  %ymm0, %ymm0, %ymm2           /* 2*center */
    vsubpd  %ymm2, %ymm1, %ymm1           /* D_i in ymm1 */

    /* D_j = j+1 - 2*center + j-1 */
    vaddpd  %ymm4, %ymm3, %ymm3           /* j-1 + j+1 */
    vsubpd  %ymm2, %ymm3, %ymm3           /* D_j in ymm3 */

    /* Load center[k+1] and center[k-1] */
    vmovupd 8(%rax,%r10,8), %ymm4         /* center[k+1] */
    vmovupd -8(%rax,%r10,8), %ymm5        /* center[k-1] */

    /* D_k = center[k+1] - 2*center + center[k-1] */
    vaddpd  %ymm5, %ymm4, %ymm4           /* center[k+1] + center[k-1] */
    vsubpd  %ymm2, %ymm4, %ymm4           /* D_k in ymm4 */

    /* sum = D_i + D_j + D_k */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1

    /* multiply by 0.125 */
    vmulpd  %ymm15, %ymm1, %ymm1

    /* result = center + 0.125 * sum */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* store */
    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     k_vector_loop

k_scalar_setup:
    /* r11 = n-1 for scalar loop bound */
    movq    %rsi, %r11
    decq    %r11
k_scalar_loop:
    cmpq    %r11, %r10
    jge     k_loop_end

    /* Scalar computation for one k */
    vmovsd  (%rax,%r10,8), %xmm0          /* center */
    vmovsd  (%rbx,%r10,8), %xmm1          /* i-1 */
    vmovsd  (%rbp,%r10,8), %xmm2          /* i+1 */
    vmovsd  (%r12,%r10,8), %xmm3          /* j-1 */
    vmovsd  (%r13,%r10,8), %xmm4          /* j+1 */
    vmovsd  8(%rax,%r10,8), %xmm5         /* center[k+1] */
    vmovsd  -8(%rax,%r10,8), %xmm6        /* center[k-1] */

    /* D_i */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    /* D_j */
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3

    /* D_k */
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5

    /* sum */
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    /* *0.125 */
    vmulsd  %xmm15, %xmm1, %xmm1

    /* +center */
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     k_scalar_loop

k_loop_end:
    /* advance to next j */
    leaq    (%rax,%rsi,8), %rax
    leaq    (%r14,%rsi,8), %r14
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%rbp,%rsi,8), %rbp
    incq    %r9
    jmp     j_loop

j_loop_end:
    incq    %r8
    jmp     i_loop

i_loop_end:
    /* swap src and dst */
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %rdi
    jnz     half_step_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
