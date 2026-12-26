/* gemver: A += u1*v1^T + u2*v2^T
 *         x += beta * A^T * y + z
 *         w += alpha * A * x
 *
 * SysV AMD64 calling convention:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
 *   r8 = u2, r9 = v2, stack: w, x, y, z
 */

    .text
    .globl gemver
    .type gemver, @function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    /* after 6 pushes (48 bytes), caller's stack args are at: */
    /* w: 56(%rsp), x: 64(%rsp), y: 72(%rsp), z: 80(%rsp) */

    movq %rdi, %r15          /* n */
    movq %rsi, %r14          /* A */
    movq %rdx, %r13          /* u1 */
    movq %rcx, %r12          /* v1 */
    movq %r8,  %rbx          /* u2 */
    movq %r9,  %rbp          /* v2 */
    movq 56(%rsp), %r8       /* w */
    movq 64(%rsp), %r9       /* x */
    movq 72(%rsp), %r10      /* y */
    movq 80(%rsp), %r11      /* z */
    /* alpha stays in xmm0, beta stays in xmm1 for the whole function */

    /* ---------------- Step 1: A += u1*v1^T + u2*v2^T ---------------- */
    xor %rax, %rax            /* i = 0 */
    movq %r14, %rdi            /* rowptr = A + i*n */
.Ls1_outer:
    cmp %r15, %rax
    jge .Ls1_done

    vmovsd (%r13,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2    /* u1[i] broadcast */
    vmovsd (%rbx,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3    /* u2[i] broadcast */

    xor %rcx, %rcx             /* j = 0 */
.Ls1_inner_vec:
    leaq 4(%rcx), %rsi
    cmp %r15, %rsi
    jg .Ls1_inner_rem

    vmovupd (%rdi,%rcx,8), %ymm4
    vmovupd (%r12,%rcx,8), %ymm5
    vmovupd (%rbp,%rcx,8), %ymm6
    vmulpd %ymm2, %ymm5, %ymm5
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm4, %ymm6, %ymm4
    vmovupd %ymm4, (%rdi,%rcx,8)

    addq $4, %rcx
    jmp .Ls1_inner_vec

.Ls1_inner_rem:
    cmp %r15, %rcx
    jge .Ls1_inner_done

    vmovsd (%rdi,%rcx,8), %xmm4
    vmovsd (%r12,%rcx,8), %xmm5
    vmovsd (%rbp,%rcx,8), %xmm6
    vmulsd %xmm2, %xmm5, %xmm5
    vmulsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vaddsd %xmm4, %xmm6, %xmm4
    vmovsd %xmm4, (%rdi,%rcx,8)

    incq %rcx
    jmp .Ls1_inner_rem

.Ls1_inner_done:
    incq %rax
    leaq (%rdi,%r15,8), %rdi    /* rowptr += n */
    jmp .Ls1_outer
.Ls1_done:

    /* ---------------- Step 2a: x += z ---------------- */
    xor %rax, %rax
.Ls2a_vec:
    leaq 4(%rax), %rcx
    cmp %r15, %rcx
    jg .Ls2a_rem

    vmovupd (%r9,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rax,8)

    addq $4, %rax
    jmp .Ls2a_vec
.Ls2a_rem:
    cmp %r15, %rax
    jge .Ls2a_done

    vmovsd (%r9,%rax,8), %xmm4
    vmovsd (%r11,%rax,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%rax,8)

    incq %rax
    jmp .Ls2a_rem
.Ls2a_done:

    /* ---------------- Step 2b: x += beta * A^T * y ---------------- */
    xor %rax, %rax              /* j = 0 */
    movq %r14, %rdi               /* rowptr = A + j*n */
.Ls2b_outer:
    cmp %r15, %rax
    jge .Ls2b_done

    vmovsd (%r10,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4     /* beta * y[j] */
    vbroadcastsd %xmm4, %ymm4

    xor %rcx, %rcx               /* i = 0 */
.Ls2b_inner_vec:
    leaq 4(%rcx), %rsi
    cmp %r15, %rsi
    jg .Ls2b_inner_rem

    vmovupd (%rdi,%rcx,8), %ymm5
    vmovupd (%r9,%rcx,8), %ymm6
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%r9,%rcx,8)

    addq $4, %rcx
    jmp .Ls2b_inner_vec

.Ls2b_inner_rem:
    cmp %r15, %rcx
    jge .Ls2b_inner_done

    vmovsd (%rdi,%rcx,8), %xmm5
    vmovsd (%r9,%rcx,8), %xmm6
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm6
    vmovsd %xmm6, (%r9,%rcx,8)

    incq %rcx
    jmp .Ls2b_inner_rem

.Ls2b_inner_done:
    incq %rax
    leaq (%rdi,%r15,8), %rdi
    jmp .Ls2b_outer
.Ls2b_done:

    /* ---------------- Step 3: w += alpha * A * x ---------------- */
    xor %rax, %rax               /* i = 0 */
    movq %r14, %rdi                /* rowptr = A + i*n */
.Ls3_outer:
    cmp %r15, %rax
    jge .Ls3_done

    vxorpd %ymm7, %ymm7, %ymm7     /* vector accumulator */
    vxorpd %xmm8, %xmm8, %xmm8     /* scalar remainder accumulator */

    xor %rcx, %rcx                /* j = 0 */
.Ls3_inner_vec:
    leaq 4(%rcx), %rsi
    cmp %r15, %rsi
    jg .Ls3_inner_rem

    vmovupd (%rdi,%rcx,8), %ymm5
    vmovupd (%r9,%rcx,8), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm7, %ymm5, %ymm7

    addq $4, %rcx
    jmp .Ls3_inner_vec

.Ls3_inner_rem:
    cmp %r15, %rcx
    jge .Ls3_reduce

    vmovsd (%rdi,%rcx,8), %xmm5
    vmovsd (%r9,%rcx,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm8

    incq %rcx
    jmp .Ls3_inner_rem

.Ls3_reduce:
    vextractf128 $1, %ymm7, %xmm9
    vaddpd %xmm9, %xmm7, %xmm7       /* xmm7 = [d0+d2, d1+d3] */
    vhaddpd %xmm7, %xmm7, %xmm7       /* xmm7[0] = d0+d1+d2+d3 */
    vaddsd %xmm8, %xmm7, %xmm7         /* + scalar remainder */
    vmulsd %xmm0, %xmm7, %xmm7          /* * alpha */
    vmovsd (%r8,%rax,8), %xmm9
    vaddsd %xmm9, %xmm7, %xmm7
    vmovsd %xmm7, (%r8,%rax,8)

    incq %rax
    leaq (%rdi,%r15,8), %rdi
    jmp .Ls3_outer
.Ls3_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size gemver, .-gemver
