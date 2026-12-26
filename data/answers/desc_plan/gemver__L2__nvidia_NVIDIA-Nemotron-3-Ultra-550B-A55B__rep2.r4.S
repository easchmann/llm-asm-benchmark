/* gemver.S - AVX2 implementation of the gemver kernel */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

.text
.global gemver
.type gemver, @function

gemver:
    /* ---------- Prologue ---------- */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp                 /* space for alpha, beta */

    movsd   %xmm0, (%rsp)             /* store alpha */
    movsd   %xmm1, 8(%rsp)            /* store beta */

    /* Register arguments */
    mov     %rdi, %rbx                /* n */
    mov     %rsi, %r12                /* A */
    mov     %rdx, %r13                /* u1 */
    mov     %rcx, %r14                /* v1 */
    mov     %r8,  %r15                /* u2 */
    mov     %r9,  %r10                /* v2 */

    /* Stack arguments (corrected offsets: 56 + 48 + 8 = 112, etc.) */
    mov     112(%rsp), %r8            /* w */
    mov     120(%rsp), %r9            /* x */
    mov     128(%rsp), %r11           /* y */
    mov     136(%rsp), %rdi           /* z */

    mov     %rbx, %rax
    sal     $3, %rax                  /* n8 = n * 8 */

    /* ============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T
     * ============================================================ */
    mov     %rbx, %rcx
    and     $-4, %rcx                 /* n4 = n & -4 */
    mov     %rcx, %rsi                /* save n4 */

    xor     %rdi, %rdi                /* i = 0 */
    mov     %r12, %rdx                /* row pointer = A */

.step1_outer:
    vmovsd  (%r13,%rdi,8), %xmm0      /* u1[i] */
    vbroadcastsd %xmm0, %ymm0
    vmovsd  (%r15,%rdi,8), %xmm1      /* u2[i] */
    vbroadcastsd %xmm1, %ymm1

    xor     %rcx, %rcx                /* j = 0 */
    cmp     %rsi, %rcx
    je      .step1_scalar

.step1_vector:
    vmovupd (%r14,%rcx,8), %ymm2      /* v1[j:j+3] */
    vmovupd (%r10,%rcx,8), %ymm3      /* v2[j:j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2       /* u1[i] * v1 */
    vmulpd  %ymm1, %ymm3, %ymm3       /* u2[i] * v2 */
    vaddpd  %ymm3, %ymm2, %ymm2       /* sum */
    vmovupd (%rdx,%rcx,8), %ymm4      /* A[i,j:j+3] */
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rcx,8)
    add     $4, %rcx
    cmp     %rsi, %rcx
    jne     .step1_vector

.step1_scalar:
    mov     %rbx, %rcx
    sub     %rsi, %rcx                /* remaining elements */
    jz      .step1_next_row
    mov     %rsi, %r11                /* start index */

.step1_scalar_loop:
    movsd   (%r14,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r10,%r11,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%rdx,%r11,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rdx,%r11,8)
    inc     %r11
    dec     %rcx
    jne     .step1_scalar_loop

.step1_next_row:
    add     %rax, %rdx                /* next row */
    inc     %rdi
    cmp     %rbx, %rdi
    jne     .step1_outer

    /* ============================================================
     * Step 2: x = x + beta*A^T*y + z
     * ============================================================ */
    movsd   8(%rsp), %xmm1            /* beta */

    mov     %rbx, %r8
    and     $-4, %r8                  /* r8 = n4 */

    mov     %rdi, %r10                /* r10 = z base */

    /* x += z */
    xor     %rdi, %rdi                /* i = 0 */
    test    %r8, %r8
    je      .step2_xz_scalar

.step2_xz_vector:
    vmovupd (%r9,%rdi,8), %ymm0       /* x */
    vmovupd (%r10,%rdi,8), %ymm1      /* z */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdi,8)
    add     $4, %rdi
    cmp     %r8, %rdi
    jne     .step2_xz_vector

.step2_xz_scalar:
    mov     %rbx, %rcx
    sub     %r8, %rcx
    jz      .step2_aty
    mov     %r8, %rdi                 /* start index */

.step2_xz_scalar_loop:
    movsd   (%r9,%rdi,8), %xmm0
    addsd   (%r10,%rdi,8), %xmm0
    movsd   %xmm0, (%r9,%rdi,8)
    inc     %rdi
    dec     %rcx
    jne     .step2_xz_scalar_loop

    /* x += beta * A^T * y */
    mov     %rbx, %rcx                /* outer counter = n */
    xor     %rdi, %rdi                /* j = 0 */
    mov     %r12, %rdx                /* A row pointer */

.step2_aty:
    vmovsd  (%r11,%rdi,8), %xmm0      /* y[j] */
    mulsd   %xmm1, %xmm0              /* * beta */
    vbroadcastsd %xmm0, %ymm0         /* factor */

    xor     %rsi, %rsi                /* i = 0 */
    test    %r8, %r8
    je      .step2_aty_scalar

.step2_aty_vector:
    vmovupd (%rdx,%rsi,8), %ymm1      /* A[j, i:i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rsi,8), %ymm2       /* x[i:i+3] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    add     $4, %rsi
    cmp     %r8, %rsi
    jne     .step2_aty_vector

.step2_aty_scalar:
    mov     %rbx, %rsi
    sub     %r8, %rsi
    jz      .step2_aty_next_row
    mov     %r8, %r10                 /* start index */

.step2_aty_scalar_loop:
    movsd   (%rdx,%r10,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r9,%r10,8), %xmm2
    movsd   %xmm2, (%r9,%r10,8)
    inc     %r10
    dec     %rsi
    jne     .step2_aty_scalar_loop

.step2_aty_next_row:
    add     %rax, %rdx
    inc     %rdi
    dec     %rcx
    jne     .step2_aty

    /* ============================================================
     * Step 3: w = w + alpha * A * x
     * ============================================================ */
    movsd   (%rsp), %xmm0             /* alpha */

    /* Reload w pointer (was overwritten in step 2) */
    mov     112(%rsp), %r8            /* w */

    mov     %rbx, %r10
    and     $-4, %r10                 /* r10 = n4 */

    xor     %rsi, %rsi                /* i = 0 */
    mov     %r12, %rdx                /* A row pointer */

.step3_outer:
    vxorpd  %ymm1, %ymm1, %ymm1       /* vector accumulator */
    vxorpd  %xmm4, %xmm4, %xmm4       /* scalar accumulator */

    xor     %rcx, %rcx                /* j = 0 */
    test    %r10, %r10
    je      .step3_scalar

.step3_vector:
    vmovupd (%rdx,%rcx,8), %ymm2      /* A[i, j:j+3] */
    vmovupd (%r9,%rcx,8), %ymm3       /* x[j:j+3] */
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %rcx
    cmp     %r10, %rcx
    jne     .step3_vector

.step3_scalar:
    mov     %rbx, %rcx
    sub     %r10, %rcx
    jz      .step3_hsum
    mov     %r10, %r11                /* start index */

.step3_scalar_loop:
    movsd   (%rdx,%r11,8), %xmm2
    mulsd   (%r9,%r11,8), %xmm2
    addsd   %xmm2, %xmm4
    inc     %r11
    dec     %rcx
    jne     .step3_scalar_loop

.step3_hsum:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1       /* xmm1[0] = sum */

    addsd   %xmm4, %xmm1              /* add scalar remainder */
    mulsd   %xmm0, %xmm1              /* * alpha */

    /* w[i] += result */
    movsd   (%r8,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%rsi,8)

    add     %rax, %rdx                /* next row */
    inc     %rsi
    cmp     %rbx, %rsi
    jne     .step3_outer

    /* ---------- Epilogue ---------- */
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

.size gemver, .-gemver
