/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64 ABI register assignment (doubles do NOT consume
 * integer register slots):
 *   n  -> rdi     alpha -> xmm0    beta -> xmm1
 *   A  -> rsi     u1 -> rdx        v1 -> rcx
 *   u2 -> r8      v2 -> r9
 *   stack args (after 6_push prologue, +48 bytes):
 *     w @ 56(%rsp), x @ 64(%rsp), y @ 72(%rsp), z @ 80(%rsp)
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

    /* Keep alpha in xmm8; stash beta in the red zone (no calls made). */
    vmovapd %xmm0, %xmm8
    vmovsd  %xmm1, -8(%rsp)

    /* Pointer setup (correct SysV mapping: doubles skip GP registers). */
    mov     %rdi, %rbx              /* rbx = n                     */
    mov     %rsi, %rbp              /* rbp = A                     */
    mov     56(%rsp), %r12          /* r12 = w                     */
    mov     64(%rsp), %r13          /* r13 = x                     */
    mov     72(%rsp), %r14          /* r14 = y                     */
    mov     80(%rsp), %r15          /* r15 = z                     */
    /* rdx = u1, rcx = v1, r8 = u2, r9 = v2 (already in registers).   */
    /* Free counters/temporaries: rax, rdi, rsi, r10, r11.            */

/* ------------------------------------------------------------------
 * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
    xor     %edi, %edi              /* i = 0          */
    xor     %esi, %esi              /* rsi = i*n      */
.LP1_i:
    cmp     %rbx, %rdi
    jge     .LP1_done
    vbroadcastsd (%rdx,%rdi,8), %ymm4    /* u1[i] */
    vbroadcastsd (%r8,%rdi,8), %ymm5     /* u2[i] */
    lea     (%rbp,%rsi,8), %rax         /* rax = A + i*n */
    mov     %rbx, %r11
    and     $-4, %r11
    xor     %r10d, %r10d
.LP1_j4:
    cmp     %r11, %r10
    jge     .LP1_tail
    vmovupd (%rcx,%r10,8), %ymm1          /* v1[j..j+3] */
    vmulpd  %ymm4, %ymm1, %ymm1           /* u1[i]*v1   */
    vmovupd (%r9,%r10,8), %ymm2           /* v2[j..j+3] */
    vmulpd  %ymm5, %ymm2, %ymm2           /* u2[i]*v2   */
    vmovupd (%rax,%r10,8), %ymm0          /* A          */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r10,8)
    add     $4, %r10
    jmp     .LP1_j4
.LP1_tail:
    cmp     %rbx, %r10
    jge     .LP1_next
    vmulsd  (%rcx,%r10,8), %xmm4, %xmm1
    vmulsd  (%r9,%r10,8), %xmm5, %xmm2
    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r10,8)
    inc     %r10
    jmp     .LP1_tail
.LP1_next:
    inc     %rdi
    add     %rbx, %rsi
    jmp     .LP1_i
.LP1_done:

/* ------------------------------------------------------------------
 * Step 2: x[i] += beta * sum_j A[j][i] * y[j],  then x += z
 * Outer loop over j (rows of A), vectorized over columns i, so the
 * result is accumulated directly into x. A is already updated.
 * ------------------------------------------------------------------ */
    vbroadcastsd -8(%rsp), %ymm10         /* beta broadcast (mem source) */
    xor     %edi, %edi                    /* j = 0 */
    xor     %esi, %esi                    /* rsi = j*n */
.LP2_j:
    cmp     %rbx, %rdi
    jge     .LP2_addz
    vbroadcastsd (%r14,%rdi,8), %ymm2     /* y[j] */
    vmulpd  %ymm10, %ymm2, %ymm2          /* beta*y[j], all lanes */
    lea     (%rbp,%rsi,8), %rax           /* rax = A + j*n */
    mov     %rbx, %r11
    and     $-4, %r11
    xor     %r10d, %r10d
.LP2_i4:
    cmp     %r11, %r10
    jge     .LP2_tail
    vmovupd (%r13,%r10,8), %ymm0          /* x */
    vmovupd (%rax,%r10,8), %ymm1          /* A[j][i..i+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)
    add     $4, %r10
    jmp     .LP2_i4
.LP2_tail:
    cmp     %rbx, %r10
    jge     .LP2_next
    vmulsd  (%rax,%r10,8), %xmm2, %xmm0   /* beta*y[j]*A[j][i] */
    vaddsd  (%r13,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r10,8)
    inc     %r10
    jmp     .LP2_tail
.LP2_next:
    inc     %rdi
    add     %rbx, %rsi
    jmp     .LP2_j
.LP2_addz:
    /* x += z */
    mov     %rbx, %r11
    and     $-4, %r11
    xor     %r10d, %r10d
.LP2_z4:
    cmp     %r11, %r10
    jge     .LP2_ztail
    vmovupd (%r15,%r10,8), %ymm1
    vmovupd (%r13,%r10,8), %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)
    add     $4, %r10
    jmp     .LP2_z4
.LP2_ztail:
    cmp     %rbx, %r10
    jge     .LP3_begin
    vmovsd  (%r13,%r10,8), %xmm0
    vaddsd  (%r15,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r10,8)
    inc     %r10
    jmp     .LP2_ztail

/* ------------------------------------------------------------------
 * Step 3: w[i] += alpha * sum_j A[i][j] * x[j]
 * Row-wise, vectorized over j, horizontal reduction at the end.
 * ------------------------------------------------------------------ */
.LP3_begin:
    xor     %edi, %edi                    /* i = 0 */
    xor     %esi, %esi                    /* rsi = i*n */
.LP3_i:
    cmp     %rbx, %rdi
    jge     .Ldone
    vxorpd  %ymm3, %ymm3, %ymm3           /* vector accumulator */
    vxorps  %xmm4, %xmm4, %xmm4           /* scalar tail accumulator */
    lea     (%rbp,%rsi,8), %rax           /* rax = A + i*n */
    mov     %rbx, %r11
    and     $-4, %r11
    xor     %r10d, %r10d
.LP3_j4:
    cmp     %r11, %r10
    jge     .LP3_tail
    vmovupd (%rax,%r10,8), %ymm0
    vmovupd (%r13,%r10,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    add     $4, %r10
    jmp     .LP3_j4
.LP3_tail:
    cmp     %rbx, %r10
    jge     .LP3_hsum
    vmovsd  (%rax,%r10,8), %xmm0
    vmulsd  (%r13,%r10,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    inc     %r10
    jmp     .LP3_tail
.LP3_hsum:
    /* horizontal sum of the 4 partial lanes in ymm3 */
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0           /* * alpha */
    vaddsd  (%r12,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdi,8)
    inc     %rdi
    add     %rbx, %rsi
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
