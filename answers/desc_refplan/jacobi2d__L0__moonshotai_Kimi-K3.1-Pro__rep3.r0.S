    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .p2align 4
jacobi2d:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd .LC0(%rip), %ymm15
    addq    %rdi, %rdi              /* two half-steps per time step */

.Lhalf_step:
    /* Set pointers for row 1 and its two source-row neighbours. */
    leaq    0(,%rsi,8), %rax        /* row stride in bytes */
    movq    %rdx, %rbx              /* source row i-1: row 0 */
    leaq    (%rdx,%rax), %r10       /* source row i: row 1 */
    leaq    (%r10,%rax), %r12       /* source row i+1: row 2 */
    leaq    (%rcx,%rax), %r11       /* destination row i: row 1 */
    movq    $1, %r8                 /* i = 1 */

.Lrow_loop:
    /* Vector end: 1 + ((n - 2) & -4). */
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

    movq    $1, %r9                 /* j = 1 */
    cmpq    %rax, %r9
    jge     .Lscalar_start

.Lvector_loop:
    vmovupd (%r10,%r9,8), %ymm0     /* centre */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector_loop

.Lscalar_start:
    leaq    -1(%rsi), %rax          /* scalar/row end: n - 1 */
    cmpq    %rax, %r9
    jge     .Lnext_row

.Lscalar_loop:
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    cmpq    %rax, %r9
    jl      .Lscalar_loop

.Lnext_row:
    leaq    0(,%rsi,8), %rax
    addq    %rax, %r10
    addq    %rax, %rbx
    addq    %rax, %r12
    addq    %rax, %r11

    incq    %r8
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8
    jl      .Lrow_loop

    xchgq   %rdx, %rcx              /* swap source and destination */
    decq    %rdi
    jnz     .Lhalf_step

    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
