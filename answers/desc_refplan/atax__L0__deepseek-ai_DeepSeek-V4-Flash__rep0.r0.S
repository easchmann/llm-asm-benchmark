/* atax.S — implementation of void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) */

    .text
    .globl  atax
    .type   atax, @function

atax:
    /* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */
    /* We keep all arrays as pointers; no stack usage. */

    /* Compute r11 = n & -4  (largest multiple of 4 <= n) */
    mov     %rsi, %r11
    and     $-4, %r11

    /* ---- Zero y[0..n-1] ---- */
    xor     %eax, %eax
.Lzero_y_vec:
    cmp     %r11, %rax
    jge     .Lzero_y_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero_y_vec
.Lzero_y_scalar:
    cmp     %rsi, %rax
    jge     .Lzero_y_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero_y_scalar
.Lzero_y_done:

    /* ---- Outer loop over rows i = 0..m-1 ---- */
    /* rdi already holds m */
    /* r9 points to tmp[0]; we will advance by 8 each iteration */
    mov     %rdx, %rbx          /* rbx = current row pointer (A + i*n*8) */
    /* r8 stays as y base */
.Lrow_loop:
    test    %rdi, %rdi
    jz      .Ldone

    /* ---- Dot product: tmp[i] = sum A[i][j] * x[j] ---- */
    /* vector part: j = 0,4,8,... < r11 */
    xor     %eax, %eax
    vxorpd  %ymm1, %ymm1, %ymm1   /* accumulator (4 lanes) */
.Ldot_vec:
    cmp     %r11, %rax
    jge     .Ldot_vec_end
    vmovupd (%rbx,%rax,8), %ymm2   /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm3   /* x[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %rax
    jmp     .Ldot_vec
.Ldot_vec_end:
    /* horizontal sum of ymm1 into a single double */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0   /* now xmm0[0] holds scalar sum */

    /* scalar tail: j from r11 to n-1 */
    mov     %r11, %rax
.Ldot_scalar:
    cmp     %rsi, %rax
    jge     .Ldot_scalar_end
    vmovsd  (%rbx,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Ldot_scalar
.Ldot_scalar_end:

    /* store tmp[i] */
    vmovsd  %xmm0, (%r9)

    /* ---- Update y[j] += A[i][j] * tmp[i] ---- */
    /* broadcast scalar to ymm0 */
    vbroadcastsd (%r9), %ymm0

    /* vector part */
    xor     %eax, %eax
.Lupdate_vec:
    cmp     %r11, %rax
    jge     .Lupdate_vec_end
    vmovupd (%rbx,%rax,8), %ymm2    /* A[i][j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%r8,%rax,8), %ymm3     /* y[j..j+3] */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lupdate_vec
.Lupdate_vec_end:

    /* scalar tail */
    mov     %r11, %rax
.Lupdate_scalar:
    cmp     %rsi, %rax
    jge     .Lupdate_scalar_end
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r8,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    inc     %rax
    jmp     .Lupdate_scalar
.Lupdate_scalar_end:

    /* advance row pointer by n*8 */
    lea     (%rbx,%rsi,8), %rbx
    /* next tmp */
    add     $8, %r9
    /* decrement row counter */
    dec     %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size atax, .-atax
