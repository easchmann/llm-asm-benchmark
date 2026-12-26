/* gemver.S
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2
 *   r9  = v2
 *   stack: w, x, y, z
 *
 * Algorithm:
 *   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x[i] += beta * sum_j A[j][i] * y[j]   (A^T * y)
 *      x[i] += z[i]
 *   3) w[i] += alpha * sum_j A[i][j] * x[j]  (A * x)
 */

    .text
    .globl gemver
    .type gemver, @function

gemver:
    /* Save callee-saved registers we will use */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Load stack args: w, x, y, z
     * Stack layout after 6 pushes (48 bytes) + original return addr (8 bytes):
     * At entry (before pushes), [rsp+8]=w [rsp+16]=x [rsp+24]=y [rsp+32]=z
     * After pushing 6 regs (48 bytes), offsets shift by +48
     */
    mov     56(%rsp), %r10   /* w */
    mov     64(%rsp), %r11   /* x */
    mov     72(%rsp), %r12   /* y */
    mov     80(%rsp), %r13   /* z */

    /* Save n, A, u1, v1, u2, v2 into stable regs */
    mov     %rdi, %r14       /* n */
    mov     %rsi, %r15       /* A */
    mov     %rdx, %rbx       /* u1 */
    mov     %rcx, %rbp       /* v1 */
    /* u2 in r8, v2 in r9 - keep as is */

    /* Save alpha, beta on stack (xmm0, xmm1) - need a bit of stack space */
    sub     $32, %rsp
    movsd   %xmm0, 0(%rsp)   /* alpha */
    movsd   %xmm1, 8(%rsp)   /* beta */

    test    %r14, %r14
    jle     .Ldone

    /* ---------- Step 1: A += outer(u1,v1) + outer(u2,v2) ---------- */
    xor     %rsi, %rsi        /* i = 0 */
.Lstep1_i:
    cmp     %r14, %rsi
    jge     .Lstep1_done

    movsd   (%rbx,%rsi,8), %xmm2   /* u1[i] */
    movsd   (%r8,%rsi,8), %xmm3    /* u2[i] */
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    /* row pointer A[i*n] */
    mov     %rsi, %rax
    imul    %r14, %rax
    lea     (%r15,%rax,8), %rdi    /* row ptr */

    xor     %rdx, %rdx             /* j = 0 */
    mov     %r14, %rcx
    sub     $3, %rcx               /* n-3 for vector bound check */
.Lstep1_j_vec:
    cmp     %rcx, %rdx
    jge     .Lstep1_j_scalar
    vmovupd (%rdi,%rdx,8), %ymm4
    vmovupd (%rbp,%rdx,8), %ymm5    /* v1[j..j+3] */
    vmovupd (%r9,%rdx,8), %ymm6     /* v2[j..j+3] */
    vmulpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    add     $4, %rdx
    jmp     .Lstep1_j_vec
.Lstep1_j_scalar:
    cmp     %r14, %rdx
    jge     .Lstep1_j_done
    movsd   (%rdi,%rdx,8), %xmm4
    movsd   (%rbp,%rdx,8), %xmm5
    movsd   (%r9,%rdx,8), %xmm6
    mulsd   %xmm2, %xmm5
    mulsd   %xmm3, %xmm6
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rdi,%rdx,8)
    inc     %rdx
    jmp     .Lstep1_j_scalar
.Lstep1_j_done:
    inc     %rsi
    jmp     .Lstep1_i
.Lstep1_done:

    /* ---------- Step 2: x[i] += beta * sum_j A[j][i]*y[j]; x[i]+=z[i] ---------- */
    /* This is A^T * y: for each row j, for each col i: x[i] += A[j][i]*y[j]
     * We accumulate into x using row-major traversal (cache friendly).
     * First, we need x temp accumulation = 0, then add beta*result + z at the end.
     * Use x array itself is input/output - initial x should NOT be zeroed since
     * final formula is x = beta*(A^T y) + z + x_original? Let's check spec:
     * "add to x the transpose of the updated A applied to y, scaled by beta, and also add z"
     * So x += beta*(A^T*y) + z. x retains its original value plus these additions.
     */

    /* We'll create a temporary accumulator on stack of n doubles for A^T*y,
     * but n is runtime - avoid dynamic alloca complexity; instead accumulate
     * directly into x using multiply-add per row contribution, scaled by beta,
     * directly added to x (since beta is constant across the whole sum, we can
     * do x[i] += beta*A[j][i]*y[j] for each j, i - distribute beta into the add).
     */

    movsd   8(%rsp), %xmm1    /* beta */
    vbroadcastsd %xmm1, %ymm1

    xor     %rdx, %rdx        /* j = 0 */
.Lstep2_j:
    cmp     %r14, %rdx
    jge     .Lstep2_j_done

    movsd   (%r12,%rdx,8), %xmm2   /* y[j] */
    mulsd   %xmm1, %xmm2           /* beta*y[j] */
    vbroadcastsd %xmm2, %ymm2

    mov     %rdx, %rax
    imul    %r14, %rax
    lea     (%r15,%rax,8), %rdi    /* row ptr A[j*n] */

    xor     %rsi, %rsi             /* i = 0 */
    mov     %r14, %rcx
    sub     $3, %rcx
.Lstep2_i_vec:
    cmp     %rcx, %rsi
    jge     .Lstep2_i_scalar
    vmovupd (%rdi,%rsi,8), %ymm3     /* A[j][i..i+3] */
    vmovupd (%r11,%rsi,8), %ymm4     /* x[i..i+3] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rsi,8)
    add     $4, %rsi
    jmp     .Lstep2_i_vec
.Lstep2_i_scalar:
    cmp     %r14, %rsi
    jge     .Lstep2_i_done
    movsd   (%rdi,%rsi,8), %xmm3
    movsd   (%r11,%rsi,8), %xmm4
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r11,%rsi,8)
    inc     %rsi
    jmp     .Lstep2_i_scalar
.Lstep2_i_done:
    inc     %rdx
    jmp     .Lstep2_j
.Lstep2_j_done:

    /* x[i] += z[i] */
    xor     %rsi, %rsi
    mov     %r14, %rcx
    sub     $3, %rcx
.Lstep2_addz_vec:
    cmp     %rcx, %rsi
    jge     .Lstep2_addz_scalar
    vmovupd (%r11,%rsi,8), %ymm3
    vmovupd (%r13,%rsi,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rsi,8)
    add     $4, %rsi
    jmp     .Lstep2_addz_vec
.Lstep2_addz_scalar:
    cmp     %r14, %rsi
    jge     .Lstep2_addz_done
    movsd   (%r11,%rsi,8), %xmm3
    movsd   (%r13,%rsi,8), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r11,%rsi,8)
    inc     %rsi
    jmp     .Lstep2_addz_scalar
.Lstep2_addz_done:

    /* ---------- Step 3: w[i] += alpha * sum_j A[i][j]*x[j] ---------- */
    movsd   0(%rsp), %xmm0    /* alpha */

    xor     %rsi, %rsi        /* i = 0 */
.Lstep3_i:
    cmp     %r14, %rsi
    jge     .Lstep3_done

    mov     %rsi, %rax
    imul    %r14, %rax
    lea     (%r15,%rax,8), %rdi   /* row ptr A[i*n] */

    vxorpd  %ymm5, %ymm5, %ymm5   /* accumulator vector = 0 */
    xorpd   %xmm6, %xmm6          /* scalar tail accumulator = 0 */

    xor     %rdx, %rdx
    mov     %r14, %rcx
    sub     $3, %rcx
.Lstep3_j_vec:
    cmp     %rcx, %rdx
    jge     .Lstep3_j_scalar
    vmovupd (%rdi,%rdx,8), %ymm3
    vmovupd (%r11,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    add     $4, %rdx
    jmp     .Lstep3_j_vec
.Lstep3_j_scalar:
    cmp     %r14, %rdx
    jge     .Lstep3_j_done
    movsd   (%rdi,%rdx,8), %xmm3
    movsd   (%r11,%rdx,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm6
    inc     %rdx
    jmp     .Lstep3_j_scalar
.Lstep3_j_done:
    /* horizontal sum of ymm5 into xmm6 */
    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5    /* xmm5 = low128 + high128 */
    haddpd  %xmm5, %xmm5           /* sum of 2 doubles */
    addsd   %xmm5, %xmm6           /* add vector sum to scalar tail sum */

    mulsd   %xmm0, %xmm6           /* alpha * sum */
    movsd   (%r10,%rsi,8), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r10,%rsi,8)

    inc     %rsi
    jmp     .Lstep3_i
.Lstep3_done:

.Ldone:
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .size gemver, .-gemver
