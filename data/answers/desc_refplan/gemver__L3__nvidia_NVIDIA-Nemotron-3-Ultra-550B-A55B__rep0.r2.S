/* gemver.S - x86-64 implementation of gemver using AVX2 */
.globl gemver
.type gemver, @function
.align 16
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (w, x, y, z) - after 6 pushes they are at 56,64,72,80(%rsp) */
    movq    56(%rsp), %r10        /* w */
    movq    64(%rsp), %r11        /* x */
    movq    72(%rsp), %rbx        /* y */
    movq    80(%rsp), %r12        /* z */

    /* Register assignment:
       rdi = n (preserved)
       rsi = row_stride = 8*n
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       r10 = w
       r11 = x
       rbx = y
       r12 = z
       r13 = A_base
       r14 = row counter (outer loops)
       r15 = n & -4 (vector column limit)
       rax = column index (inner loops)
       rbp = current row pointer (A)
       xmm0 = alpha, xmm1 = beta
    */

    movq    %rsi, %r13            /* r13 = A_base */
    movq    %rdi, %rsi
    shlq    $3, %rsi              /* rsi = row_stride = 8*n */
    movq    %rdi, %r15
    andq    $-4, %r15             /* r15 = n & -4 */

    /* ------------------------------------------------------------
     * Step 1: A += u1*v1^T + u2*v2^T
     * ----------------------------------------------------------*/
    movq    %r13, %rbp            /* rbp = current row of A */
    movq    %rdi, %r14            /* r14 = row counter = n */

.Lrow_loop1:
    vmovsd  (%rdx), %xmm2         /* load u1[i] */
    vmovsd  (%r8), %xmm3          /* load u2[i] */
    vbroadcastsd %xmm2, %ymm2     /* broadcast u1_i */
    vbroadcastsd %xmm3, %ymm3     /* broadcast u2_i */

    xorq    %rax, %rax            /* column index = 0 */
    cmpq    %r15, %rax
    jge     .Lcol_scalar1         /* skip vector loop if n < 4 */

.Lcol_vec1:
    vmovupd (%rcx,%rax,8), %ymm4  /* v1[j..j+3] */
    vmovupd (%r9,%rax,8), %ymm5   /* v2[j..j+3] */
    vmovupd (%rbp,%rax,8), %ymm6  /* A[i][j..j+3] */

    vmulpd  %ymm2, %ymm4, %ymm7   /* u1_i * v1 */
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7   /* u2_i * v2 */
    vaddpd  %ymm7, %ymm6, %ymm6

    vmovupd %ymm6, (%rbp,%rax,8)  /* store back */
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lcol_vec1

.Lcol_scalar1:
    cmpq    %rdi, %rax
    jge     .Lrow_done1
    movsd   (%rcx,%rax,8), %xmm4
    movsd   (%r9,%rax,8), %xmm5
    movsd   (%rbp,%rax,8), %xmm6
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rbp,%rax,8)
    addq    $1, %rax
    jmp     .Lcol_scalar1

.Lrow_done1:
    addq    $8, %rdx              /* u1++ */
    addq    $8, %r8               /* u2++ */
    addq    %rsi, %rbp            /* next row */
    decq    %r14
    jnz     .Lrow_loop1

    /* ------------------------------------------------------------
     * Step 2: x += beta * A^T * y
     * ----------------------------------------------------------*/
    movq    %r13, %rbp            /* rbp = current row of A */
    movq    %rdi, %r14            /* r14 = row counter = n */

.Lrow_loop2:
    vmovsd  (%rbx), %xmm4         /* load y[r] */
    vmulsd  %xmm1, %xmm4, %xmm4   /* beta * y[r] */
    vbroadcastsd %xmm4, %ymm4     /* broadcast */

    xorq    %rax, %rax
    cmpq    %r15, %rax
    jge     .Lcol_scalar2         /* skip vector loop if n < 4 */

.Lcol_vec2:
    vmovupd (%rbp,%rax,8), %ymm5  /* A[r][c..c+3] */
    vmovupd (%r11,%rax,8), %ymm6  /* x[c..c+3] */
    vmulpd  %ymm4, %ymm5, %ymm7   /* beta*y[r] * A */
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)  /* store x */
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lcol_vec2

.Lcol_scalar2:
    cmpq    %rdi, %rax
    jge     .Lrow_done2
    movsd   (%rbp,%rax,8), %xmm5
    movsd   (%r11,%rax,8), %xmm6
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Lcol_scalar2

.Lrow_done2:
    addq    $8, %rbx              /* y++ */
    addq    %rsi, %rbp            /* next row */
    decq    %r14
    jnz     .Lrow_loop2

    /* ------------------------------------------------------------
     * Step 3: x += z
     * ----------------------------------------------------------*/
    xorq    %rax, %rax
    cmpq    %r15, %rax
    jge     .Lcol_scalar3         /* skip vector loop if n < 4 */

.Lcol_vec3:
    vmovupd (%r11,%rax,8), %ymm4  /* x */
    vmovupd (%r12,%rax,8), %ymm5  /* z */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lcol_vec3

.Lcol_scalar3:
    cmpq    %rdi, %rax
    jge     .Lstep3_done
    movsd   (%r11,%rax,8), %xmm4
    movsd   (%r12,%rax,8), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Lcol_scalar3

.Lstep3_done:

    /* ------------------------------------------------------------
     * Step 4: w += alpha * A * x
     * ----------------------------------------------------------*/
    movq    %r13, %rbp            /* rbp = current row of A */
    movq    %rdi, %r14            /* r14 = row counter = n */

.Lrow_loop4:
    vxorpd  %ymm6, %ymm6, %ymm6   /* zero vector sum */
    xorq    %rax, %rax
    cmpq    %r15, %rax
    jge     .Lcol_scalar4         /* skip vector loop if n < 4 */

.Lcol_vec4:
    vmovupd (%rbp,%rax,8), %ymm4  /* A[i][j..j+3] */
    vmovupd (%r11,%rax,8), %ymm5  /* x[j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lcol_vec4

    /* Horizontal sum of ymm6 */
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6   /* result in low 64 bits of xmm6 */

.Lcol_scalar4:
    cmpq    %rdi, %rax
    jge     .Ldot_done4
    movsd   (%rbp,%rax,8), %xmm4
    movsd   (%r11,%rax,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm6
    addq    $1, %rax
    jmp     .Lcol_scalar4

.Ldot_done4:
    mulsd   %xmm0, %xmm6          /* alpha * dot */
    movsd   (%r10), %xmm7         /* load w[i] */
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r10)         /* store w[i] */
    addq    $8, %r10              /* w++ */
    addq    %rsi, %rbp            /* next row */
    decq    %r14
    jnz     .Lrow_loop4

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
