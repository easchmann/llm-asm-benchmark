.section .rodata
.align 32
.LC0:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %rbp
    pushq   %r13

    /* Broadcast 0.2 to ymm15 (all 4 lanes) */
    vbroadcastsd .LC0(%rip), %ymm15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Half-steps = 2 * tsteps */
    addq    %rdi, %rdi          # rdi = 2*tsteps

    /* r13 = n - 1 */
    movq    %rsi, %r13
    decq    %r13

    /* rbp = stride = n * 8 */
    movq    %rsi, %rbp
    salq    $3, %rbp            # n * 8

    /* rax = vector_limit = 1 + ((n-2) & -4) */
    movq    %rsi, %rax
    subq    $2, %rax            # n-2
    andq    $-4, %rax           # align down to multiple of 4
    addq    $1, %rax            # 1 + ...

.HalfStepLoop:
    /* Set up row pointers for i = 1 */
    /* src base in rdx, dst base in rcx */
    leaq    (%rdx,%rbp), %r10   # r10 = src row 1 (i)
    movq    %rdx, %rbx          # rbx = src row 0 (i-1)
    leaq    (%rdx,%rbp,2), %r12 # r12 = src row 2 (i+1)
    leaq    (%rcx,%rbp), %r11   # r11 = dst row 1 (i)
    movq    $1, %r8             # r8 = row index i = 1

.RowLoop:
    /* Vectorized column loop: j = 1, 5, 9, ... < vector_limit */
    movq    $1, %r9             # r9 = column index j = 1

.VectorColLoop:
    /* Load center, left, right, up, down */
    vmovupd (%r10,%r9,8), %ymm0         # center
    vmovupd -8(%r10,%r9,8), %ymm1       # left
    vmovupd 8(%r10,%r9,8), %ymm2        # right
    vmovupd (%rbx,%r9,8), %ymm3         # up
    vmovupd (%r12,%r9,8), %ymm4         # down

    /* Sum = center + left + right + up + down */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    /* Multiply by 0.2 */
    vmulpd  %ymm15, %ymm0, %ymm0

    /* Store to destination */
    vmovupd %ymm0, (%r11,%r9,8)

    /* Next vector chunk */
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .VectorColLoop

    /* Scalar column loop: j from current r9 to n-2 */
.ScalarColLoop:
    cmpq    %r13, %r9
    jge     .RowAdvance

    /* Load each neighbor into a register to match vector loop pattern */
    vmovsd  (%r10,%r9,8), %xmm0         # center
    vmovsd  -8(%r10,%r9,8), %xmm1       # left
    vmovsd  8(%r10,%r9,8), %xmm2        # right
    vmovsd  (%rbx,%r9,8), %xmm3         # up
    vmovsd  (%r12,%r9,8), %xmm4         # down

    /* Sum = center + left + right + up + down */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    /* Multiply by 0.2 (use xmm15 which holds 0.2 in low 64 bits) */
    vmulsd  %xmm15, %xmm0, %xmm0

    /* Store to destination */
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .ScalarColLoop

.RowAdvance:
    /* Advance row pointers by one stride */
    addq    %rbp, %r10
    addq    %rbp, %rbx
    addq    %rbp, %r12
    addq    %rbp, %r11
    incq    %r8
    cmpq    %r13, %r8
    jl      .RowLoop

    /* Swap src and dst for next half-step */
    xchgq   %rdx, %rcx

    /* Next half-step */
    decq    %rdi
    jnz     .HalfStepLoop

    /* Restore callee-saved registers */
    popq    %r13
    popq    %rbp
    popq    %r12
    popq    %rbx

    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
