/*
 * gemver implementation in x86-64 assembly (AVX2)
 * Computes:
 *   A = A + u1*v1^T + u2*v2^T
 *   x = x + beta*A^T*y + z
 *   w = w + alpha*A*x
 * All vectors length n, A is n x n row-major.
 */

.globl gemver
.type gemver, @function
.align 16
gemver:
    /* ---------- prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- load stack arguments (w, x, y, z) ---------- */
    /* After 5 pushes, stack offsets: w=48, x=56, y=64, z=72 */
    movq    48(%rsp), %r10        /* w */
    movq    56(%rsp), %r11        /* x */
    movq    64(%rsp), %rbx        /* y */
    movq    72(%rsp), %r12        /* z */

    /* ---------- initial register setup ---------- */
    movq    %rdi, %r14            /* r14 = n */
    movq    %rsi, %r13            /* r13 = current row of A */
    movq    %rdi, %r15
    andq    $-4, %r15             /* r15 = n & -4 (vector loop bound) */
    leaq    (%rdi,%rdi,8), %r8    /* r8 = 9*n? No, row stride = 8*n bytes */
    /* Better: compute row_stride = 8*n */
    leaq    (,%rdi,8), %r8        /* r8 = 8*n (row stride in bytes) */

    /* alpha in xmm0, beta in xmm1 (keep them there) */

    /* ============================================================
     * Step 1: A += outer(u1,v1) + outer(u2,v2)
     * ============================================================ */
    xorq    %rax, %rax            /* rax = row index i */
10: /* outer loop over rows */
    cmpq    %r14, %rax
    jge     19f                   /* if i >= n, done */

    /* broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = u1[i] */
    vmovsd  (%r8,%rax,8), %xmm3   /* u2 is in r8? Wait: u2 is in r8 per calling convention */
    /* Registers: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2 */
    vmovsd  (%r8,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = u2[i] */

    xorq    %rdi, %rdi            /* rdi = column index j */
11: /* vectorized inner loop (4 doubles per iteration) */
    cmpq    %r15, %rdi
    jge     12f                   /* if j >= n& -4, go to tail */

    vmovupd (%rcx,%rdi,8), %ymm4  /* v1[j:j+3] */
    vmovupd (%r9,%rdi,8), %ymm5   /* v2[j:j+3] */
    vmovupd (%r13,%rdi,8), %ymm6  /* A[i][j:j+3] */

    vmulpd  %ymm4, %ymm2, %ymm4   /* u1[i]*v1 */
    vmulpd  %ymm5, %ymm3, %ymm5   /* u2[i]*v2 */
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rdi,8)  /* store back */

    addq    $4, %rdi
    jmp     11b

12: /* scalar tail for columns */
    cmpq    %r14, %rdi
    jge     13f
    vmovsd  (%rcx,%rdi,8), %xmm4
    vmovsd  (%r9,%rdi,8), %xmm5
    vmovsd  (%r13,%rdi,8), %xmm6
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rdi,8)
    incq    %rdi
    jmp     12b

13: /* next row */
    addq    %r8, %r13             /* r13 += row_stride (8*n) */
    incq    %rax
    jmp     10b

19: /* end of step1 */

    /* ============================================================
     * Step 2: x += beta * A^T * y
     * Iterate rows r of A: for each column c, x[c] += beta * y[r] * A[r][c]
     * ============================================================ */
    xorq    %rax, %rax            /* rax = row index r */
    movq    %rsi, %r13            /* r13 = A (reset to first row) */
20: /* outer loop over rows */
    cmpq    %r14, %rax
    jge     29f                   /* if r >= n, done */

    /* load beta * y[r] and broadcast */
    vmovsd  (%rbx,%rax,8), %xmm4  /* y[r] */
    vmulsd  %xmm1, %xmm4, %xmm4   /* beta * y[r] */
    vbroadcastsd %xmm4, %ymm4     /* ymm4 = beta * y[r] */

    xorq    %rdi, %rdi            /* rdi = column index c */
21: /* vectorized inner loop */
    cmpq    %r15, %rdi
    jge     22f

    vmovupd (%r13,%rdi,8), %ymm5  /* A[r][c:c+3] */
    vmovupd (%r11,%rdi,8), %ymm6  /* x[c:c+3] */
    vmulpd  %ymm5, %ymm4, %ymm5   /* (beta*y[r]) * A[r][c:c+3] */
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rdi,8)  /* store back to x */

    addq    $4, %rdi
    jmp     21b

22: /* scalar tail */
    cmpq    %r14, %rdi
    jge     23f
    vmovsd  (%r13,%rdi,8), %xmm5
    vmovsd  (%r11,%rdi,8), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rdi,8)
    incq    %rdi
    jmp     22b

23: /* next row */
    addq    %r8, %r13             /* r13 += row_stride */
    incq    %rax
    jmp     20b

29: /* end of step2 */

    /* ============================================================
     * Step 3: x += z
     * ============================================================ */
    xorq    %rdi, %rdi            /* rdi = index */
30: /* vectorized */
    cmpq    %r15, %rdi
    jge     31f

    vmovupd (%r11,%rdi,8), %ymm4  /* x */
    vmovupd (%r12,%rdi,8), %ymm5  /* z */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdi,8)

    addq    $4, %rdi
    jmp     30b

31: /* scalar tail */
    cmpq    %r14, %rdi
    jge     39f
    vmovsd  (%r11,%rdi,8), %xmm4
    vmovsd  (%r12,%rdi,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rdi,8)
    incq    %rdi
    jmp     31b

39: /* end of step3 */

    /* ============================================================
     * Step 4: w += alpha * A * x
     * For each row i: w[i] += alpha * dot(A[i], x)
     * ============================================================ */
    xorq    %rax, %rax            /* rax = row index i */
    movq    %rsi, %r13            /* r13 = A (reset to first row) */
40: /* outer loop over rows */
    cmpq    %r14, %rax
    jge     49f                   /* if i >= n, done */

    /* dot product accumulator */
    vxorpd  %ymm4, %ymm4, %ymm4   /* ymm4 = 0 (4 lanes) */

    xorq    %rdi, %rdi            /* rdi = column index */
41: /* vectorized dot product */
    cmpq    %r15, %rdi
    jge     42f

    vmovupd (%r13,%rdi,8), %ymm5  /* A[i][j:j+3] */
    vmovupd (%r11,%rdi,8), %ymm6  /* x[j:j+3] */
    vmulpd  %ymm5, %ymm6, %ymm5   /* A * x */
    vaddpd  %ymm5, %ymm4, %ymm4   /* accumulate */

    addq    $4, %rdi
    jmp     41b

42: /* scalar tail for dot product */
    vxorpd  %xmm5, %xmm5, %xmm5   /* scalar accumulator */
    cmpq    %r14, %rdi
    jge     43f
    vmovsd  (%r13,%rdi,8), %xmm6
    vmovsd  (%r11,%rdi,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rdi
    jmp     42b

43: /* reduce ymm4 (4 lanes) to scalar and add xmm5 */
    /* Extract lanes and sum */
    vextractf128 $1, %ymm4, %xmm6  /* high 128 bits */
    vaddpd  %xmm6, %xmm4, %xmm4    /* add high to low */
    vhaddpd %xmm4, %xmm4, %xmm4    /* horizontal add */
    vhaddpd %xmm4, %xmm4, %xmm4    /* now xmm4[0] = sum of 4 lanes */
    vaddsd  %xmm5, %xmm4, %xmm4    /* add scalar tail */

    /* multiply by alpha */
    vmulsd  %xmm0, %xmm4, %xmm4    /* alpha * dot */

    /* w[i] += alpha * dot */
    vmovsd  (%r10,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%rax,8)

    /* next row */
    addq    %r8, %r13             /* r13 += row_stride */
    incq    %rax
    jmp     40b

49: /* end of step4 */

    /* ---------- epilogue ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
