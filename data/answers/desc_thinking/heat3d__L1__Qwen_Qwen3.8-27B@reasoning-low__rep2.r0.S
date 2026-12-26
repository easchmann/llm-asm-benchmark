/* heat3d - 3D heat equation solver using AVX vectorization along k
 * void heat3d(long tsteps, long n, double *A, double *B)
 * System V x86-64 calling convention: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

.text
.globl heat3d
.type heat3d, @function

.section .rodata
.align 16
.Lconst_0125:
    .quad 0x3F80000000000000    # double 0.125

.text

heat3d:
    push   rbx
    push   rbp
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 40

    /* ---- prologue: set up registers and constants ---- */
    mov    rbx, rsi             /* rbx  = n */
    mov    r12, rdx             /* r12  = A */
    mov    r13, rcx             /* r13  = B */
    mov    r15, rdi             /* r15  = tsteps */

    /* r14 = n * 8 (byte stride for one element in j or k) */
    mov    r14, rbx
    shl    r14, 3

    /* [rsp+0]  = n*n*8 (byte stride for one i step) */
    mov    rax, r14
    imul   rax, rbx
    mov    [rsp], rax

    /* [rsp+8]  = n-2 (interior loop limit) */
    lea    rax, [rbx - 2]
    mov    [rsp+8], rax

    /* [rsp+16] = n-5 (vector loop: max k for which 4 consecutive fit) */
    lea    rax, [rbx - 5]
    mov    [rsp+16], rax

    /* ymm7 = [0.125, 0.125, 0.125, 0.125] */
    vbroadcastsd ymm7, .Lconst_0125(%rip)

.tstep_loop:
    /* ================================================================
     * Half-step 1:  B[i][j][k] = f(A)  for all interior (i,j,k)
     *   source = A (r12),  dest = B (r13)
     * ================================================================ */
    mov    r10, [rsp]           /* r10 = n^2 * 8 */

    mov    rdi, 1               /* i = 1 */
.i_loop_a2b:
    mov    rcx, rdi
    imul   rcx, r10             /* rcx = i * n^2 * 8 */
    mov    rsi, 1               /* j = 1 */
.j_loop_a2b:
    mov    rdx, rsi
    imul   rdx, r14             /* rdx = j * n * 8 */

    /* r8 = byte offset for (i, j, k=1) */
    mov    r8, rcx
    add    r8, rdx
    add    r8, 8

    mov    r9, 1                /* k = 1 */
    mov    rax, [rsp+16]       /* rax = n-5 (vec loop guard) */
    cmp    r9, rax
    jg     .k_scalar_a2b

/* --- AVX vector loop: 4 consecutive k values --- */
.k_vec_a2b:
    vmovupd ymm0, [r12 + r8]           /* center[4]   */
    vmovupd ymm1, [r12 + r8 - 8]       /* (k-1)[4]    */
    vmovupd ymm2, [r12 + r8 + 8]       /* (k+1)[4]    */
    vmovupd ymm3, [r12 + r8 - r14]     /* (j-1)[4]    */
    vmovupd ymm4, [r12 + r8 + r14]     /* (j+1)[4]    */
    vmovupd ymm5, [r12 + r8 - r10]     /* (i-1)[4]    */
    vmovupd ymm6, [r12 + r8 + r10]     /* (i+1)[4]    */

    /* sum6 = (k-1)+(k+1) + (j-1)+(j+1) + (i-1)+(i+1) */
    vaddpd ymm1, ymm2, ymm1
    vaddpd ymm3, ymm4, ymm3
    vaddpd ymm5, ymm6, ymm5
    vaddpd ymm1, ymm3, ymm1
    vaddpd ymm1, ymm5, ymm1

    /* result = 0.125 * (2*center + sum6) */
    vaddpd ymm0, ymm0, ymm0
    vaddpd ymm0, ymm1, ymm0
    vmulpd ymm0, ymm7, ymm0

    vmovupd [r13 + r8], ymm0

    add    r8, 32
    add    r9, 4
    cmp    r9, rax
    jle    .k_vec_a2b

/* --- scalar epilogue for remaining k (0..3 elements) --- */
.k_scalar_a2b:
    cmp    r9, [rsp+8]
    jg     .j_next_a2b

.k_scalar_body_a2b:
    movsd  xmm0, [r12 + r8]
    movsd  xmm1, [r12 + r8 - 8]
    movsd  xmm2, [r12 + r8 + 8]
    movsd  xmm3, [r12 + r8 - r14]
    movsd  xmm4, [r12 + r8 + r14]
    movsd  xmm5, [r12 + r8 - r10]
    movsd  xmm6, [r12 + r8 + r10]

    addsd  xmm1, xmm2
    addsd  xmm3, xmm4
    addsd  xmm5, xmm6
    addsd  xmm1, xmm3
    addsd  xmm1, xmm5

    addsd  xmm0, xmm0
    addsd  xmm0, xmm1
    mulsd  xmm0, xmm7

    movsd  [r13 + r8], xmm0

    add    r8, 8
    inc    r9
    cmp    r9, [rsp+8]
    jle    .k_scalar_body_a2b

.j_next_a2b:
    inc    rsi
    cmp    rsi, [rsp+8]
    jle    .j_loop_a2b

    inc    rdi
    cmp    rdi, [rsp+8]
    jle    .i_loop_a2b

    /* ================================================================
     * Half-step 2:  A[i][j][k] = f(B)  for all interior (i,j,k)
     *   source = B (r13),  dest = A (r12)
     * ================================================================ */
    mov    r10, [rsp]           /* r10 = n^2 * 8 */

    mov    rdi, 1
.i_loop_b2a:
    mov    rcx, rdi
    imul   rcx, r10
    mov    rsi, 1
.j_loop_b2a:
    mov    rdx, rsi
    imul   rdx, r14

    mov    r8, rcx
    add    r8, rdx
    add    r8, 8

    mov    r9, 1
    mov    rax, [rsp+16]
    cmp    r9, rax
    jg     .k_scalar_b2a

.k_vec_b2a:
    vmovupd ymm0, [r13 + r8]
    vmovupd ymm1, [r13 + r8 - 8]
    vmovupd ymm2, [r13 + r8 + 8]
    vmovupd ymm3, [r13 + r8 - r14]
    vmovupd ymm4, [r13 + r8 + r14]
    vmovupd ymm5, [r13 + r8 - r10]
    vmovupd ymm6, [r13 + r8 + r10]

    vaddpd ymm1, ymm2, ymm1
    vaddpd ymm3, ymm4, ymm3
    vaddpd ymm5, ymm6, ymm5
    vaddpd ymm1, ymm3, ymm1
    vaddpd ymm1, ymm5, ymm1

    vaddpd ymm0, ymm0, ymm0
    vaddpd ymm0, ymm1, ymm0
    vmulpd ymm0, ymm7, ymm0

    vmovupd [r12 + r8], ymm0

    add    r8, 32
    add    r9, 4
    cmp    r9, rax
    jle    .k_vec_b2a

.k_scalar_b2a:
    cmp    r9, [rsp+8]
    jg     .j_next_b2a

.k_scalar_body_b2a:
    movsd  xmm0, [r13 + r8]
    movsd  xmm1, [r13 + r8 - 8]
    movsd  xmm2, [r13 + r8 + 8]
    movsd  xmm3, [r13 + r8 - r14]
    movsd  xmm4, [r13 + r8 + r14]
    movsd  xmm5, [r13 + r8 - r10]
    movsd  xmm6, [r13 + r8 + r10]

    addsd  xmm1, xmm2
    addsd  xmm3, xmm4
    addsd  xmm5, xmm6
    addsd  xmm1, xmm3
    addsd  xmm1, xmm5

    addsd  xmm0, xmm0
    addsd  xmm0, xmm1
    mulsd  xmm0, xmm7

    movsd  [r12 + r8], xmm0

    add    r8, 8
    inc    r9
    cmp    r9, [rsp+8]
    jle    .k_scalar_body_b2a

.j_next_b2a:
    inc    rsi
    cmp    rsi, [rsp+8]
    jle    .j_loop_b2a

    inc    rdi
    cmp    rdi, [rsp+8]
    jle    .i_loop_b2a

    /* ---- next timestep ---- */
    dec    r15
    jnz    .tstep_loop

    /* ---- epilogue ---- */
    add    rsp, 40
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    pop    rbx
    ret

.size heat3d, .-heat3d
