/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * 1) A = A + u1 v1^T + u2 v2^T
 * 2) x = x + beta * A^T y + z      (uses A from step 1)
 * 3) w = w + alpha * A x           (uses A from step 1 and x from step 2)
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
 * Uses AVX/AVX2 (no AVX-512, no FMA, no calls).
 */
    .text
    .p2align 4
    .globl  gemver
    .type   gemver, @function
gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Keep alpha in xmm8; stash beta in the red zone (leaf function). */
    vmovapd %xmm0, %xmm8
    vmovsd  %xmm1, -8(%rsp)

    /* Pointer setup.
     * On entry: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rdx,
     *           u1=%rcx, v1=%r8, u2=%r9, and the rest on the stack. */
    mov     %rdx, %rbx              /* rbx = A   */
    mov     %rcx, %rbp              /* rbp = u1  */
    mov     56(%rsp), %r10          /* r10 = v2  */
    mov     64(%rsp), %r14          /* r14 = w   */
    mov     72(%rsp), %r15          /* r15 = x   */
    mov     80(%rsp), %r12          /* r12 = y   */
    mov     88(%rsp), %r13          /* r13 = z   */
    /* rdi = n, r8 = v1, r9 = u2 (already in registers) */

/* ------------------------------------------------------------------
 * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
    xor     %esi, %esi              /* i = 0          */
    xor     %edx, %edx              /* rdx = i*n      */
.LP1_i:
    cmp     %rdi, %rsi
    jge     .LP1_done
    vbroadcastsd (%rbp,%rsi,8), %ymm4    /* u1[i] */
    vbroadcastsd (%r9,%rsi,8), %ymm5     /* u2[i] */
    lea     (%rbx,%rdx,8), %rax         /* rax = A + i*n */
    mov     %rdi, %r11
    and     $-4, %r11
    xor     %ecx, %ecx
.LP1_j4:
    cmp     %r11, %rcx
    jge     .LP1_tail
    vmovupd (%r8,%rcx,8), %ymm1           /* v1[j..j+3] */
    vmulpd  %ymm4, %ymm1, %ymm1           /* u1[i]*v1   */
    vmovupd (%r10,%rcx,8), %ymm2          /* v2[j..j+3] */
    vmulpd  %ymm5, %ymm2, %ymm2           /* u2[i]*v2   */
    vmovupd (%rax,%rcx,8), %ymm0          /* A          */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rcx,8)
    add     $4, %rcx
    jmp     .LP1_j4
.LP1_tail:
    cmp     %rdi, %rcx
    jge     .LP1_next
    vmulsd  (%r8,%rcx,8), %xmm4, %xmm1
    vmulsd  (%r10,%rcx,8), %xmm5, %xmm2
    vmovsd  (%rax,%rcx,8), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rcx,8)
    inc     %rcx
    jmp     .LP1_tail
.LP1_next:
    inc     %rsi
    add     %rdi, %rdx
    jmp     .LP1_i
.LP1_done:

/* ------------------------------------------------------------------
 * Step 2: x[i] += beta * sum_j A[j][i] * y[j],  then x += z
 * Outer loop over j (rows of A), vectorized over columns i, so the
 * result is accumulated directly into x. A is already updated.
 * ------------------------------------------------------------------ */
    vbroadcastsd -8(%rsp), %ymm10         /* beta broadcast (mem source) */
    xor     %esi, %esi                    /* j = 0 */
    xor     %edx, %edx                    /* rdx = j*n */
.LP2_j:
    cmp     %rdi, %rsi
    jge     .LP2_addz
    vbroadcastsd (%r12,%rsi,8), %ymm2     /* y[j] */
    vmulpd  %ymm10, %ymm2, %ymm2          /* beta*y[j], all lanes */
    lea     (%rbx,%rdx,8), %rax           /* rax = A + j*n */
    mov     %rdi, %r11
    and     $-4, %r11
    xor     %ecx, %ecx
.LP2_i4:
    cmp     %r11, %rcx
    jge     .LP2_tail
    vmovupd (%r15,%rcx,8), %ymm0          /* x */
    vmovupd (%rax,%rcx,8), %ymm1          /* A[j][i..i+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rcx,8)
    add     $4, %rcx
    jmp     .LP2_i4
.LP2_tail:
    cmp     %rdi, %rcx
    jge     .LP2_next
    vmulsd  (%rax,%rcx,8), %xmm2, %xmm0   /* beta*y[j]*A[j][i] */
    vaddsd  (%r15,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rcx,8)
    inc     %rcx
    jmp     .LP2_tail
.LP2_next:
    inc     %rsi
    add     %rdi, %rdx
    jmp     .LP2_j
.LP2_addz:
    /* x += z */
    mov     %rdi, %r11
    and     $-4, %r11
    xor     %ecx, %ecx
.LP2_z4:
    cmp     %r11, %rcx
    jge     .LP2_ztail
    vmovupd (%r13,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rcx,8)
    add     $4, %rcx
    jmp     .LP2_z4
.LP2_ztail:
    cmp     %rdi, %rcx
    jge     .LP3_begin
    vmovsd  (%r15,%rcx,8), %xmm0
    vaddsd  (%r13,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rcx,8)
    inc     %rcx
    jmp     .LP2_ztail

/* ------------------------------------------------------------------
 * Step 3: w[i] += alpha * sum_j A[i][j] * x[j]
 * Row-wise, vectorized over j, horizontal reduction at the end.
 * ------------------------------------------------------------------ */
.LP3_begin:
    xor     %esi, %esi                    /* i = 0 */
    xor     %edx, %edx                    /* rdx = i*n */
.LP3_i:
    cmp     %rdi, %rsi
    jge     .Ldone
    vxorpd  %ymm3, %ymm3, %ymm3           /* vector accumulator */
    vxorps  %xmm4, %xmm4, %xmm4           /* scalar tail accumulator */
    lea     (%rbx,%rdx,8), %rax           /* rax = A + i*n */
    mov     %rdi, %r11
    and     $-4, %r11
    xor     %ecx, %ecx
.LP3_j4:
    cmp     %r11, %rcx
    jge     .LP3_tail
    vmovupd (%rax,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    add     $4, %rcx
    jmp     .LP3_j4
.LP3_tail:
    cmp     %rdi, %rcx
    jge     .LP3_hsum
    vmovsd  (%rax,%rcx,8), %xmm0
    vmulsd  (%r15,%rcx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    inc     %rcx
    jmp     .LP3_tail
.LP3_hsum:
    /* horizontal sum of the 4 partial lanes in ymm3 */
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  (%r14,%rsi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rsi,8)
    inc     %rsi
    add     %rdi, %rdx
    jmp     .LP3_i

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemver, .-gemver
