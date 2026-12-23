/*
 * jacobi2d - 2D Jacobi iteration (AVX2 optimized)
 * 
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 * 
 * System V ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

    .globl jacobi2d
    .type  jacobi2d, @function

    .section .rodata
    .align 32
.Lconst_0_2:
    .dqu   0x3FC999999999999A
    .dqu   0x3FC999999999999A
    .dqu   0x3FC999999999999A
    .dqu   0x3FC999999999999A

.text
jacobi2d:
    push   rbp
    mov    rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   r8
    push   r9
    push   r10
    push   r11
    sub    rsp, 16

    /* Save arguments */
    mov    r12, rdi       /* r12 = tsteps */
    mov    r13, rsi       /* r13 = n      */
    mov    r14, rdx       /* r14 = A      */
    mov    r15, rcx       /* r15 = B      */

    /* Precompute */
    mov    r8, r13
    shl    r8, 3          /* r8 = row_stride = n * 8 */
    mov    r9, r13
    sub    r9, 2          /* r9 = n_minus_2          */

    /* Preload 0.2 constant into ymm5 */
    vmovupd ymm5, .Lconst_0_2

    /* ===== Timestep loop ===== */
.tstep_loop:

    /* ---- Sweep 1: read A, write B ---- */
    mov    r10, r14
    add    r10, r8        /* r10 = &A[1][0] (first interior row) */
    mov    r11, r15
    add    r11, r8        /* r11 = &B[1][0] */
    mov    rdi, r9        /* rdi = row loop counter */

.sweep1_rows:
    /* Set up pointers for current row */
    lea    rax, [r10 + 8]         /* &A[i][1]   */
    lea    rbx, [r10 - r8 + 8]    /* &A[i-1][1] */
    lea    rcx, [r10 + r8 + 8]    /* &A[i+1][1] */
    lea    rdx, [r11 + 8]         /* &B[i][1]   */

    /* AVX2 main loop: process 4 doubles per iteration */
    mov    rsi, r9
    shr    rsi, 2               /* rsi = (n-2) / 4 */

.sweep1_avx2:
    test   rsi, rsi
    jz     .sweep1_tail
    vmovupd ymm0, [rax - 8]     /* left neighbors  */
    vmovupd ymm1, [rax]         /* current         */
    vmovupd ymm2, [rax + 8]     /* right neighbors */
    vmovupd ymm3, [rbx]         /* above           */
    vmovupd ymm4, [rcx]         /* below           */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3
    vaddpd  ymm0, ymm0, ymm4
    vmulpd  ymm0, ymm0, ymm5
    vmovupd [rdx], ymm0
    add     rax, 32
    add     rbx, 32
    add     rcx, 32
    add     rdx, 32
    dec     rsi
    jnz     .sweep1_avx2

    /* Scalar tail: handle (n-2) % 4 remaining elements */
.sweep1_tail:
    mov    rsi, r9
    and    rsi, 3

.sweep1_tail_loop:
    test   rsi, rsi
    jz     .sweep1_row_done
    movsd   xmm0, [rax - 8]
    addsd   [rax], xmm0
    addsd   [rax + 8], xmm0
    addsd   [rbx], xmm0
    addsd   [rcx], xmm0
    mulsd   .Lconst_0_2, xmm0
    movsd   xmm0, [rdx]
    add     rax, 8
    add     rbx, 8
    add     rcx, 8
    add     rdx, 8
    dec     rsi
    jmp     .sweep1_tail_loop

.sweep1_row_done:
    add    r10, r8
    add    r11, r8
    dec    rdi
    jnz    .sweep1_rows

    /* ---- Sweep 2: read B, write A ---- */
    mov    r10, r15
    add    r10, r8        /* r10 = &B[1][0] */
    mov    r11, r14
    add    r11, r8        /* r11 = &A[1][0] */
    mov    rdi, r9        /* row loop counter */

.sweep2_rows:
    lea    rax, [r10 + 8]         /* &B[i][1]   */
    lea    rbx, [r10 - r8 + 8]    /* &B[i-1][1] */
    lea    rcx, [r10 + r8 + 8]    /* &B[i+1][1] */
    lea    rdx, [r11 + 8]         /* &A[i][1]   */

    mov    rsi, r9
    shr    rsi, 2

.sweep2_avx2:
    test   rsi, rsi
    jz     .sweep2_tail
    vmovupd ymm0, [rax - 8]
    vmovupd ymm1, [rax]
    vmovupd ymm2, [rax + 8]
    vmovupd ymm3, [rbx]
    vmovupd ymm4, [rcx]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3
    vaddpd  ymm0, ymm0, ymm4
    vmulpd  ymm0, ymm0, ymm5
    vmovupd [rdx], ymm0
    add     rax, 32
    add     rbx, 32
    add     rcx, 32
    add     rdx, 32
    dec     rsi
    jnz     .sweep2_avx2

.sweep2_tail:
    mov    rsi, r9
    and    rsi, 3

.sweep2_tail_loop:
    test   rsi, rsi
    jz     .sweep2_row_done
    movsd   xmm0, [rax - 8]
    addsd   [rax], xmm0
    addsd   [rax + 8], xmm0
    addsd   [rbx], xmm0
    addsd   [rcx], xmm0
    mulsd   .Lconst_0_2, xmm0
    movsd   xmm0, [rdx]
    add     rax, 8
    add     rbx, 8
    add     rcx, 8
    add     rdx, 8
    dec     rsi
    jmp     .sweep2_tail_loop

.sweep2_row_done:
    add    r10, r8
    add    r11, r8
    dec    rdi
    jnz    .sweep2_rows

    /* Next timestep */
    dec    r12
    jnz    .tstep_loop

    /* Epilogue */
    add    rsp, 16
    pop    r11
    pop    r10
    pop    r9
    pop    r8
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size jacobi2d, .-jacobi2d
