    .text
    .globl atax
    .type atax, @function
atax:
    /* Save callee-saved registers we need */
    push   %rbx
    push   %r12
    push   %r13

    /* Register layout:
       rdi = m (row count)
       rsi = n
       rdx = A pointer (advanced per row)
       rcx = x pointer (kept in r12)
       r8  = y base
       r9  = tmp pointer (advanced per row)
       r10 = loop index j
       r11 = n & ~3 (vector count)
       r12 = x base
       r13 = n (saved for row advance)
    */
    mov    %rcx, %r12        /* r12 = x */
    mov    %rsi, %r13        /* r13 = n */

    /* ---- Clear y vector part ---- */
    xor    %eax, %eax
    mov    %r13, %r11
    and    $-4, %r11         /* r11 = n & ~3 */
    test   %r11, %r11
    je     .Lclear_y_scalar
    vxorpd %ymm0, %ymm0, %ymm0
.Lclear_y_vector:
    vmovupd %ymm0, (%r8,%rax,8)
    add    $4, %rax
    cmp    %r11, %rax
    jl     .Lclear_y_vector

.Lclear_y_scalar:
    cmp    %r13, %rax
    jge    .Lrow_loop_init
.Lclear_y_scalar_loop:
    vmovsd %xmm0, (%r8,%rax,8)
    inc    %rax
    cmp    %r13, %rax
    jl     .Lclear_y_scalar_loop

.Lrow_loop_init:
    /* rdi already = m, rdx = A, r9 = tmp */

.Lrow_loop:
    test   %rdi, %rdi
    jle    .Ldone

    /* ---- Dot product tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd %ymm0, %ymm0, %ymm0   /* accumulate in ymm0 = 4 partial sums */
    xor    %ecx, %ecx            /* j = 0 (use rcx as loop counter) */
    mov    %r11, %r10            /* vector limit */
    test   %r10, %r10
    je     .Ldot_scalar
.Ldot_vector:
    vmovupd (%rdx,%rcx,8), %ymm1      /* load 4 A values */
    vmovupd (%r12,%rcx,8), %ymm2      /* load 4 x values */
    vmulpd %ymm2, %ymm1, %ymm1        /* A*x */
    vaddpd %ymm1, %ymm0, %ymm0        /* accumulate */
    add    $4, %rcx
    cmp    %r10, %rcx
    jl     .Ldot_vector

    /* Reduce ymm0 to single scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0        /* sum of two 128-bit halves */
    vunpckhpd %xmm0, %xmm0, %xmm1     /* xmm1 = high element */
    vaddsd %xmm1, %xmm0, %xmm0        /* add high to low */
    vmovshdup %xmm0, %xmm1            /* xmm1 = second element */
    vaddsd %xmm1, %xmm0, %xmm0        /* add second to low */
    jmp    .Ldot_scalar

.Ldot_scalar:
    cmp    %r13, %rcx
    jge    .Lstore_tmp
.Ldot_scalar_loop:
    vmovsd (%rdx,%rcx,8), %xmm1       /* A[i][j] */
    vmovsd (%r12,%rcx,8), %xmm2       /* x[j] */
    vmulsd %xmm2, %xmm1, %xmm1        /* A*x */
    vaddsd %xmm1, %xmm0, %xmm0        /* accumulate */
    inc    %rcx
    cmp    %r13, %rcx
    jl     .Ldot_scalar_loop

.Lstore_tmp:
    vmovsd %xmm0, (%r9)               /* tmp[i] = dot product */

    /* ---- Update y[j] += A[i][j] * tmp[i] ---- */
    vbroadcastsd (%r9), %ymm0         /* broadcast tmp[i] */
    xor    %ecx, %ecx
    mov    %r11, %r10
    test   %r10, %r10
    je     .Lupdate_y_scalar
.Lupdate_y_vector:
    vmovupd (%rdx,%rcx,8), %ymm1      /* load 4 A values */
    vmulpd %ymm0, %ymm1, %ymm1        /* A * tmp[i] */
    vmovupd (%r8,%rcx,8), %ymm2       /* load 4 y values */
    vaddpd %ymm2, %ymm1, %ymm1        /* y + A*tmp[i] */
    vmovupd %ymm1, (%r8,%rcx,8)       /* store back */
    add    $4, %rcx
    cmp    %r10, %rcx
    jl     .Lupdate_y_vector

.Lupdate_y_scalar:
    cmp    %r13, %rcx
    jge    .Lnext_row
.Lupdate_y_scalar_loop:
    vmovsd (%rdx,%rcx,8), %xmm1       /* A[i][j] */
    vmulsd %xmm0, %xmm1, %xmm1        /* A * tmp[i] (but xmm0 may have stale data) */
    vmovsd (%r8,%rcx,8), %xmm2        /* y[j] */
    vaddsd %xmm2, %xmm1, %xmm1        /* y + A*tmp[i] */
    vmovsd %xmm1, (%r8,%rcx,8)        /* store */
    inc    %rcx
    cmp    %r13, %rcx
    jl     .Lupdate_y_scalar_loop

.Lnext_row:
    /* Advance A by n*8, tmp by 8 */
    mov    %r13, %rax
    shl    $3, %rax                  /* n*8 */
    add    %rax, %rdx
    add    $8, %r9
    dec    %rdi
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
    .size atax, .-atax
