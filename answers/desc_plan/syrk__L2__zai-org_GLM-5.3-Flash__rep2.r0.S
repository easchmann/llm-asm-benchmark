/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C = alpha*A*A^T + beta*C on the lower triangle (j <= i) of C, row-major.
 * Entries above the diagonal of C are left untouched.
 *
 * GNU assembler, AT&T syntax, x86-64 SysV. Uses AVX (256-bit) plus
 * VEX-encoded SSE2 scalar ops for remainders. No AVX-512, no library calls.
 *
 * Args at entry: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *                rdx = C, rcx = A
 */

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    /* copy pointer arguments out of volatile registers */
    mov rbp, rcx              /* rbp = pristine A base */
    mov r15, rdx              /* r15 = C base (row-i base, advanced per row) */

    /* keep alpha / beta */
    vmovsd xmm14, xmm0        /* xmm14 = alpha */
    vmovsd xmm15, xmm1        /* xmm15 = beta */
    vbroadcastsd ymm6, xmm15  /* ymm6 = beta broadcast (4 doubles) */

    /* strides in bytes */
    lea r8,  [rsi*8]          /* r8 = 8*m  (A row stride, also k-loop limit) */
    lea r9,  [rdi*8]          /* r9 = 8*n  (C row stride) */

    mov r14, rbp              /* r14 = A base (row-i base) */
    xor r12d, r12d            /* i = 0 */

.row_loop:
    /* ---- beta pre-scale of C row i, elements 0..i inclusive ---- */
    lea rcx, [r12*8 + 8]      /* limit = 8*(i+1) bytes */
    xor eax, eax              /* q = 0 byte offset */
.beta_vec:
    lea r11, [rax + 32]
    cmp r11, rcx
    ja .beta_tail
    vmulpd ymm2, ymm6, [r15 + rax]
    vmovupd [r15 + rax], ymm2
    add rax, 32
    jmp .beta_vec
.beta_tail:
    cmp rax, rcx
    jae .beta_done
    vmovsd xmm10, [r15 + rax]
    vmulsd xmm10, xmm10, xmm15
    vmovsd [r15 + rax], xmm10
    add rax, 8
    jmp .beta_tail
.beta_done:

    /* ---- columns: j = 0 .. i inclusive, rbx = A row j base ---- */
    mov rbx, rbp
    xor r13d, r13d
.j_loop:
    /* dot(row_i(A), row_j(A)): ymm0, ymm1 vector accumulators, xmm11 tail */
    vxorpd xmm0, xmm0, xmm0
    vxorpd xmm1, xmm1, xmm1
    vxorpd xmm11, xmm11, xmm11
    xor r10d, r10d            /* k byte offset */

.k_vec64:
    lea r11, [r10 + 64]
    cmp r11, r8
    ja .k_vec32
    vmovupd ymm2, [r14 + r10]
    vmovupd ymm3, [rbx + r10]
    vmulpd ymm2, ymm2, ymm3
    vaddpd ymm0, ymm0, ymm2
    vmovupd ymm2, [r14 + r10 + 32]
    vmovupd ymm3, [rbx + r10 + 32]
    vmulpd ymm2, ymm2, ymm3
    vaddpd ymm1, ymm1, ymm2
    add r10, 64
    jmp .k_vec64

.k_vec32:
    lea r11, [r10 + 32]
    cmp r11, r8
    ja .k_tail
    vmovupd ymm2, [r14 + r10]
    vmovupd ymm3, [rbx + r10]
    vmulpd ymm2, ymm2, ymm3
    vaddpd ymm0, ymm0, ymm2
    add r10, 32
    jmp .k_vec32

.k_tail:
    cmp r10, r8
    jae .k_reduce
    vmovsd xmm10, [r14 + r10]
    vmulsd xmm10, xmm10, [rbx + r10]
    vaddsd xmm11, xmm11, xmm10
    add r10, 8
    jmp .k_tail

.k_reduce:
    /* horizontal sum of ymm0 and ymm1 into xmm0 lane 0 */
    vextractf128 xmm10, ymm0, 1
    vaddpd xmm0, xmm0, xmm10
    vextractf128 xmm10, ymm1, 1
    vaddpd xmm1, xmm1, xmm10
    vaddpd xmm0, xmm0, xmm1
    vpermilpd xmm10, xmm0, 1
    vaddsd xmm0, xmm0, xmm10
    /* fold scalar tail (zero if tail never ran) */
    vaddsd xmm0, xmm0, xmm11
    /* scale by alpha, add beta*C[i][j] (already pre-scaled), store */
    vmulsd xmm0, xmm0, xmm14
    vaddsd xmm0, xmm0, [r15 + r13*8]
    vmovsd [r15 + r13*8], xmm0

    add rbx, r8               /* next row j of A */
    inc r13
    cmp r13, r12
    jle .j_loop

    /* ---- next row ---- */
    add r14, r8               /* A row i+1 */
    add r15, r9               /* C row i+1 */
    inc r12
    cmp r12, rdi
    jl .row_loop

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

    .size syrk, . - syrk
