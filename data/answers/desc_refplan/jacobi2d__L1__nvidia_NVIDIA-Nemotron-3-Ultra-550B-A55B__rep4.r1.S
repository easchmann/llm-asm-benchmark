.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Load constant 0.2 into ymm15 (broadcast to all 4 lanes) */
    vbroadcastsd .LC0(%rip), %ymm15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Convert tsteps to half-step count (2 * tsteps) */
    sal     $1, %rdi

    /* r14 = n - 1 (row loop limit) */
    mov     %rsi, %r14
    dec     %r14

    /* r13 = stride = 8 * n (bytes per row) */
    mov     %rsi, %r13
    sal     $3, %r13

    /* rax = vector loop limit = 1 + ((n - 2) & -4) */
    mov     %rsi, %rax
    sub     $2, %rax
    and     $-4, %rax
    add     $1, %rax

.Lhalf_step:
    /* Initialize row pointers for interior row i = 1 */
    /* rbx = src row i-1 (row 0) */
    mov     %rdx, %rbx
    /* r10 = src row i   (row 1) */
    mov     %rdx, %r10
    add     %r13, %r10
    /* r12 = src row i+1 (row 2) */
    mov     %r10, %r12
    add     %r13, %r12
    /* r11 = dst row i   (row 1) */
    mov     %rcx, %r11
    add     %r13, %r11
    /* r8 = row index i */
    mov     $1, %r8

.Lrow_loop:
    /* r9 = column index j */
    mov     $1, %r9

.Lvec_loop:
    /* Vectorized loop: process 4 columns at a time while j < vec_limit */
    cmp     %rax, %r9
    jge     .Lscalar_loop

    /* ymm0 = center (A[i][j..j+3]) */
    vmovupd (%r10,%r9,8), %ymm0
    /* ymm1 = left   (A[i][j-1..j+2]) */
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* ymm1 = right  (A[i][j+1..j+4]) */
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* ymm1 = top    (A[i-1][j..j+3]) */
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* ymm1 = bottom (A[i+1][j..j+3]) */
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* Multiply by 0.2 */
    vmulpd  %ymm15, %ymm0, %ymm0
    /* Store to B[i][j..j+3] */
    vmovupd %ymm0, (%r11,%r9,8)

    add     $4, %r9
    jmp     .Lvec_loop

.Lscalar_loop:
    /* Scalar loop: process remaining columns while j < n-1 */
    cmp     %r14, %r9
    jge     .Lrow_next

    /* xmm0 = center */
    vmovsd  (%r10,%r9,8), %xmm0
    /* xmm1 = left */
    vmovsd  -8(%r10,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* xmm1 = right */
    vmovsd  8(%r10,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* xmm1 = top */
    vmovsd  (%rbx,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* xmm1 = bottom */
    vmovsd  (%r12,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* Multiply by 0.2 (low 64 bits of ymm15) */
    vmulsd  %xmm15, %xmm0, %xmm0
    /* Store to B[i][j] */
    vmovsd  %xmm0, (%r11,%r9,8)

    inc     %r9
    jmp     .Lscalar_loop

.Lrow_next:
    /* Advance row pointers by one stride (8*n bytes) */
    add     %r13, %rbx
    add     %r13, %r10
    add     %r13, %r12
    add     %r13, %r11
    inc     %r8
    cmp     %r14, %r8
    jl      .Lrow_loop

    /* End of half-step: swap source and destination pointers */
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lhalf_step

.Lfunc_end:
    /* Epilogue */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size jacobi2d, .Lfunc_end - jacobi2d

.section .rodata
.align 8
.LC0:
    .double 0.2

