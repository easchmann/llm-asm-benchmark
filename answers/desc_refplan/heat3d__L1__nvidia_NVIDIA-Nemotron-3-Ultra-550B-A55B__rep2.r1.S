.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee‑saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Half‑steps = 2 * tsteps */
    shl     $1, %rdi

    /* r15 = 8 * n * n (bytes per i‑plane) */
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15

    /* r11 = vector limit = 1 + ((n-2) & -4) */
    mov     %rsi, %r11
    sub     $2, %r11
    and     $-4, %r11
    add     $1, %r11

    /* Broadcast 0.125 to ymm15 */
    vmovapd c_0_125(%rip), %ymm15

.half_step_loop:
    /* i loop (1 .. n-2) */
    mov     $1, %r8
.i_loop:
    lea     -2(%rsi), %r10        /* r10 = n-2 (temporary for bound) */
    cmp     %r10, %r8
    jg      .end_i_loop

    /* j loop (1 .. n-2) */
    mov     $1, %r9
.j_loop:
    lea     -2(%rsi), %r10        /* r10 = n-2 */
    cmp     %r10, %r9
    jg      .end_j_loop

    /* Compute 8*n in r10 (reuse after bound check) */
    mov     %rsi, %r10
    shl     $3, %r10              /* r10 = 8*n */

    /* Compute source line pointer rax = source + 8*((i*n + j)*n) */
    mov     %r8, %rax
    imul    %rsi, %rax            /* i*n */
    add     %r9, %rax             /* i*n + j */
    imul    %rsi, %rax            /* (i*n + j)*n */
    shl     $3, %rax              /* *8 */
    add     %rdx, %rax            /* + source base */

    /* Compute destination line pointer r14 = dest + 8*((i*n + j)*n) */
    mov     %r8, %r14
    imul    %rsi, %r14
    add     %r9, %r14
    imul    %rsi, %r14
    shl     $3, %r14
    add     %rcx, %r14

    /* Neighbour line pointers */
    mov     %rax, %rbx
    sub     %r15, %rbx            /* i-1 line */
    mov     %rax, %rbp
    add     %r15, %rbp            /* i+1 line */
    lea     (%rax,%r10), %r13     /* j+1 line: rax + 8*n */
    mov     %rax, %r12
    sub     %r10, %r12            /* j-1 line: rax - 8*n */

    /* Vectorised k loop (k = 1, 5, 9 ... while k < r11) */
    mov     $1, %r10              /* reuse r10 as k index */
.vector_loop:
    cmp     %r11, %r10
    jge     .scalar_loop

    /* c = centre */
    vmovupd (%rax,%r10,8), %ymm0

    /* d_i = (i+1) - 2*c + (i-1) */
    vmovupd (%rbp,%r10,8), %ymm1
    vmovupd (%rbx,%r10,8), %ymm2
    vaddpd  %ymm0, %ymm0, %ymm3
    vsubpd  %ymm3, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3

    /* d_j = (j+1) - 2*c + (j-1) */
    vmovupd (%r13,%r10,8), %ymm1
    vmovupd (%r12,%r10,8), %ymm2
    vaddpd  %ymm0, %ymm0, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4

    /* d_k = (k+1) - 2*c + (k-1) */
    vmovupd 8(%rax,%r10,8), %ymm1
    vmovupd -8(%rax,%r10,8), %ymm2
    vaddpd  %ymm0, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5

    /* result = c + 0.125*(d_i + d_j + d_k) */
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r14,%r10,8)

    add     $4, %r10
    jmp     .vector_loop

.scalar_loop:
    /* Use r11 as scalar bound (n-2) */
    lea     -2(%rsi), %r11
.scalar_loop_start:
    cmp     %r11, %r10
    jg      .end_k_loop

    /* Scalar computation for one k */
    vmovsd  (%rax,%r10,8), %xmm0

    vmovsd  (%rbp,%r10,8), %xmm1
    vmovsd  (%rbx,%r10,8), %xmm2
    vaddsd  %xmm0, %xmm0, %xmm3
    vsubsd  %xmm3, %xmm1, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3

    vmovsd  (%r13,%r10,8), %xmm1
    vmovsd  (%r12,%r10,8), %xmm2
    vaddsd  %xmm0, %xmm0, %xmm4
    vsubsd  %xmm4, %xmm1, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  8(%rax,%r10,8), %xmm1
    vmovsd  -8(%rax,%r10,8), %xmm2
    vaddsd  %xmm0, %xmm0, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5

    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%r10,8)

    inc     %r10
    jmp     .scalar_loop_start

.end_k_loop:
    /* Recompute vector limit for next (i,j) */
    mov     %rsi, %r11
    sub     $2, %r11
    and     $-4, %r11
    add     $1, %r11

    inc     %r9
    jmp     .j_loop

.end_j_loop:
    inc     %r8
    jmp     .i_loop

.end_i_loop:
    /* Swap source and destination pointers */
    mov     %rdx, %r10
    mov     %rcx, %rdx
    mov     %r10, %rcx

    dec     %rdi
    jnz     .half_step_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size heat3d, .-heat3d
