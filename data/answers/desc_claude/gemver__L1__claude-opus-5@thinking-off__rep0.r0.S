    .text
    .globl gemver
    .type gemver, @function

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Load stack args */
    mov     16(%rbp), %r10          /* w */
    mov     24(%rbp), %r11          /* x */
    mov     32(%rbp), %r12          /* y */
    mov     40(%rbp), %r13          /* z */

    /* Save pointers in callee-saved / stable regs */
    mov     %rdi, %r14              /* n */
    mov     %rsi, %r15              /* A */

    /* alpha in xmm0, beta in xmm1 -> keep broadcast later */

    test    %r14, %r14
    jle     .Ldone

/* ============================================================
   Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
   ============================================================ */
    xor     %rax, %rax              /* i = 0 */
    mov     %r15, %rbx              /* row pointer = A */
.Lp1_row:
    /* broadcast u1[i], u2[i] */
    vbroadcastsd (%rdx,%rax,8), %ymm2    /* u1[i] */
    vbroadcastsd (%r8,%rax,8), %ymm3     /* u2[i] */

    xor     %rsi, %rsi              /* j = 0 */
    mov     %r14, %rdi
    and     $-4, %rdi               /* n & ~3 */
    test    %rdi, %rdi
    jle     .Lp1_tail
.Lp1_v4:
    vmovupd (%rcx,%rsi,8), %ymm4    /* v1[j..] */
    vmovupd (%r9,%rsi,8), %ymm5     /* v2[j..] */
    vmovupd (%rbx,%rsi,8), %ymm6    /* A[i][j..] */
    vfmadd231pd %ymm2, %ymm4, %ymm6
    vfmadd231pd %ymm3, %ymm5, %ymm6
    vmovupd %ymm6, (%rbx,%rsi,8)
    add     $4, %rsi
    cmp     %rdi, %rsi
    jl      .Lp1_v4
.Lp1_tail:
    cmp     %r14, %rsi
    jge     .Lp1_next
.Lp1_s:
    vmovsd  (%rcx,%rsi,8), %xmm4
    vmovsd  (%r9,%rsi,8), %xmm5
    vmovsd  (%rbx,%rsi,8), %xmm6
    vfmadd231sd %xmm2, %xmm4, %xmm6
    vfmadd231sd %xmm3, %xmm5, %xmm6
    vmovsd  %xmm6, (%rbx,%rsi,8)
    add     $1, %rsi
    cmp     %r14, %rsi
    jl      .Lp1_s
.Lp1_next:
    lea     (%rbx,%r14,8), %rbx     /* next row */
    add     $1, %rax
    cmp     %r14, %rax
    jl      .Lp1_row

/* ============================================================
   Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
   Accumulate column-wise: for each row j, x += beta*y[j]*A[j][:]
   To avoid changing x before it's fully used, we fold beta into
   the scalar: x[i] += (beta*y[j]) * A[j][i]
   ============================================================ */
    /* xmm1 = beta */
    xor     %rax, %rax              /* j = 0 */
    mov     %r15, %rbx              /* row ptr */
.Lp2_row:
    vmovsd  (%r12,%rax,8), %xmm2    /* y[j] */
    vmulsd  %xmm1, %xmm2, %xmm2     /* beta*y[j] */
    vbroadcastsd %xmm2, %ymm2

    xor     %rsi, %rsi
    mov     %r14, %rdi
    and     $-4, %rdi
    test    %rdi, %rdi
    jle     .Lp2_tail
.Lp2_v4:
    vmovupd (%rbx,%rsi,8), %ymm4
    vmovupd (%r11,%rsi,8), %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm5
    vmovupd %ymm5, (%r11,%rsi,8)
    add     $4, %rsi
    cmp     %rdi, %rsi
    jl      .Lp2_v4
.Lp2_tail:
    cmp     %r14, %rsi
    jge     .Lp2_next
.Lp2_s:
    vmovsd  (%rbx,%rsi,8), %xmm4
    vmovsd  (%r11,%rsi,8), %xmm5
    vfmadd231sd %xmm2, %xmm4, %xmm5
    vmovsd  %xmm5, (%r11,%rsi,8)
    add     $1, %rsi
    cmp     %r14, %rsi
    jl      .Lp2_s
.Lp2_next:
    lea     (%rbx,%r14,8), %rbx
    add     $1, %rax
    cmp     %r14, %rax
    jl      .Lp2_row

/* ============================================================
   Phase 3: x[i] += z[i]
   ============================================================ */
    xor     %rsi, %rsi
    mov     %r14, %rdi
    and     $-4, %rdi
    test    %rdi, %rdi
    jle     .Lp3_tail
.Lp3_v4:
    vmovupd (%r11,%rsi,8), %ymm4
    vmovupd (%r13,%rsi,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rsi,8)
    add     $4, %rsi
    cmp     %rdi, %rsi
    jl      .Lp3_v4
.Lp3_tail:
    cmp     %r14, %rsi
    jge     .Lp4
.Lp3_s:
    vmovsd  (%r11,%rsi,8), %xmm4
    vmovsd  (%r13,%rsi,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rsi,8)
    add     $1, %rsi
    cmp     %r14, %rsi
    jl      .Lp3_s

/* ============================================================
   Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
   ============================================================ */
.Lp4:
    /* xmm0 = alpha */
    xor     %rax, %rax              /* i */
    mov     %r15, %rbx              /* row ptr */
    mov     %r14, %r9
    and     $-4, %r9                /* vector limit */
.Lp4_row:
    vxorpd  %ymm4, %ymm4, %ymm4     /* acc vec */
    vxorpd  %xmm6, %xmm6, %xmm6     /* acc scalar */
    xor     %rsi, %rsi
    test    %r9, %r9
    jle     .Lp4_tail
.Lp4_v4:
    vmovupd (%rbx,%rsi,8), %ymm2
    vmovupd (%r11,%rsi,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm4
    add     $4, %rsi
    cmp     %r9, %rsi
    jl      .Lp4_v4
.Lp4_tail:
    cmp     %r14, %rsi
    jge     .Lp4_reduce
.Lp4_s:
    vmovsd  (%rbx,%rsi,8), %xmm2
    vmovsd  (%r11,%rsi,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm6
    add     $1, %rsi
    cmp     %r14, %rsi
    jl      .Lp4_s
.Lp4_reduce:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    /* w[i] += alpha * acc */
    vmovsd  (%r10,%rax,8), %xmm5
    vfmadd231sd %xmm0, %xmm4, %xmm5
    vmovsd  %xmm5, (%r10,%rax,8)

    lea     (%rbx,%r14,8), %rbx
    add     $1, %rax
    cmp     %r14, %rax
    jl      .Lp4_row

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
