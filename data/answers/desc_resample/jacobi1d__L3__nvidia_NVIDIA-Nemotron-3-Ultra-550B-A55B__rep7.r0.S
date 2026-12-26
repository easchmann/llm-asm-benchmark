.section .rodata
.align 8
one_third:
    .double 1.0/3.0

.section .text
.align 16
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Arguments:
     *   rdi = tsteps
     *   rsi = n
     *   rdx = A (double*)
     *   rcx = B (double*)
     */

    /* Compute interior element count = n - 2 */
    mov     r8, rsi
    sub     r8, 2                /* r8 = interior_count (n-2) */

    /* Broadcast 1.0/3.0 to ymm0 (4 x double) */
    vmovsd  xmm0, [rel one_third]
    vbroadcastsd ymm0, xmm0

.outer_loop:
    /* ========== Update B from A ========== */
    /* Vectorized part: process 4 elements per iteration */
    mov     r10, r8
    shr     r10, 2               /* r10 = vec_count = interior_count / 4 */
    xor     r11, r11             /* r11 = byte offset for A[i-1] base (starts at 0) */
    test    r10, r10
    jz      .L_scalar_B_start

.align 16
.L_vec_B:
    /* Load A[i-1], A[i], A[i+1] for 4 consecutive i values */
    /* Indices covered: i = 1 + 4*j .. 4 + 4*j */
    /* A[i-1] at offset r11 + 0  */
    /* A[i]   at offset r11 + 8  */
    /* A[i+1] at offset r11 + 16 */
    vmovupd ymm1, [rdx + r11]            /* A[i-1] .. A[i+2] */
    vmovupd ymm2, [rdx + r11 + 8]        /* A[i]   .. A[i+3] */
    vmovupd ymm3, [rdx + r11 + 16]       /* A[i+1] .. A[i+4] */

    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vmulpd  ymm1, ymm1, ymm0             /* (sum) / 3.0 */

    /* Store to B[i] .. B[i+3] at offset r11 + 8 */
    vmovupd [rcx + r11 + 8], ymm1

    add     r11, 32                      /* Advance by 4 doubles (32 bytes) */
    dec     r10
    jnz     .L_vec_B

.L_scalar_B_start:
    /* Scalar cleanup for remaining 0..3 elements */
    /* r11 = bytes processed for A[i-1] base = 4 * vec_count * 8 */
    /* Elements processed = r11 / 8 */
    mov     r9, r11
    shr     r9, 3                        /* r9 = elements_processed */
    add     r9, 1                        /* r9 = i (first scalar index) */
    lea     r10, [rsi - 1]               /* r10 = n - 1 (exclusive upper bound) */
    jmp     .L_scalar_B_check

.align 4
.L_scalar_B_loop:
    /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 */
    vmovsd  xmm1, [rdx + r9*8 - 8]       /* A[i-1] */
    vaddsd  xmm1, xmm1, [rdx + r9*8]     /* + A[i] */
    vaddsd  xmm1, xmm1, [rdx + r9*8 + 8] /* + A[i+1] */
    vmulsd  xmm1, xmm1, xmm0             /* * 1/3 (xmm0 low lane) */
    vmovsd  [rcx + r9*8], xmm1           /* B[i] */
    inc     r9
.L_scalar_B_check:
    cmp     r9, r10
    jl      .L_scalar_B_loop

    /* ========== Update A from B ========== */
    /* Vectorized part */
    mov     r10, r8
    shr     r10, 2
    xor     r11, r11
    test    r10, r10
    jz      .L_scalar_A_start

.align 16
.L_vec_A:
    vmovupd ymm1, [rcx + r11]            /* B[i-1] .. B[i+2] */
    vmovupd ymm2, [rcx + r11 + 8]        /* B[i]   .. B[i+3] */
    vmovupd ymm3, [rcx + r11 + 16]       /* B[i+1] .. B[i+4] */

    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vmulpd  ymm1, ymm1, ymm0

    vmovupd [rdx + r11 + 8], ymm1        /* Store to A[i] .. A[i+3] */

    add     r11, 32
    dec     r10
    jnz     .L_vec_A

.L_scalar_A_start:
    mov     r9, r11
    shr     r9, 3
    add     r9, 1
    /* r10 still holds n-1 */
    jmp     .L_scalar_A_check

.align 4
.L_scalar_A_loop:
    vmovsd  xmm1, [rcx + r9*8 - 8]
    vaddsd  xmm1, xmm1, [rcx + r9*8]
    vaddsd  xmm1, xmm1, [rcx + r9*8 + 8]
    vmulsd  xmm1, xmm1, xmm0
    vmovsd  [rdx + r9*8], xmm1
    inc     r9
.L_scalar_A_check:
    cmp     r9, r10
    jl      .L_scalar_A_loop

    /* Next time step */
    dec     rdi
    jnz     .outer_loop

    ret

.size jacobi1d, .-jacobi1d
