    .text
    .globl gemver
    .type gemver, @function
    .p2align 4
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack arguments (after the 5 pushes above the offsets grow by 40):
    movq 48(%rsp), %r10          /* w */
    movq 56(%rsp), %r11          /* x */
    movq 64(%rsp), %rbx          /* y */
    movq 72(%rsp), %r12          /* z */

    # Registers: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    #            xmm0=alpha, xmm1=beta
    movq %rdi, %rax
    andq $-4, %rax
    movq %rax, %r15              /* r15 = n & -4  (vector bulk limit) */

    # -----------------------------------------------------------------
    # Step 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # -----------------------------------------------------------------
    movq %rsi, %r13              /* r13 = pointer to current row of A */
    xorl %r14d, %r14d            /* i = 0 */

.L_row1:
    vbroadcastsd (%rdx,%r14,8), %ymm2    /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3     /* u2[i] */

    xorl %eax, %eax
    cmpq %r15, %rax
    jge .L_tail1
.L_vec1:
    vmulpd (%rcx,%rax,8), %ymm2, %ymm4   /* u1[i] * v1[j..j+3] */
    vmulpd (%r9,%rax,8), %ymm3, %ymm5    /* u2[i] * v2[j..j+3] */
    vaddpd (%r13,%rax,8), %ymm4, %ymm4   /* A + u1*v1 */
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .L_vec1

.L_tail1:
    cmpq %rdi, %rax
    jge .L_next1
.L_sca1:
    vmovsd (%r13,%rax,8), %xmm4
    vmovsd (%rcx,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    addq $1, %rax
    cmpq %rdi, %rax
    jl .L_sca1

.L_next1:
    leaq (,%rdi,8), %rax
    addq %rax, %r13              /* next row of A */
    incq %r14
    cmpq %rdi, %r14
    jl .L_row1

    # -----------------------------------------------------------------
    # Step 2:  x[i] += beta * sum_j A[j][i] * y[j]
    #          done row by row of the updated A:
    #          x[c] += (beta*y[r]) * A[r][c]
    # -----------------------------------------------------------------
    movq %rsi, %r13
    xorl %r14d, %r14d            /* r = 0 */

.L_row2:
    vmovsd (%rbx,%r14,8), %xmm2          /* y[r] */
    vmulsd %xmm1, %xmm2, %xmm2           /* t = beta*y[r] */
    vbroadcastsd %xmm2, %ymm3            /* broadcast t */

    xorl %eax, %eax
    cmpq %r15, %rax
    jge .L_tail2
.L_vec2:
    vmulpd (%r13,%rax,8), %ymm3, %ymm4   /* t * A[r][c..] */
    vaddpd (%r11,%rax,8), %ymm4, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .L_vec2

.L_tail2:
    cmpq %rdi, %rax
    jge .L_next2
.L_sca2:
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r11,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    addq $1, %rax
    cmpq %rdi, %rax
    jl .L_sca2

.L_next2:
    leaq (,%rdi,8), %rax
    addq %rax, %r13
    incq %r14
    cmpq %rdi, %r14
    jl .L_row2

    # -----------------------------------------------------------------
    # Step 3:  x[i] += z[i]
    # -----------------------------------------------------------------
    xorl %eax, %eax
    cmpq %r15, %rax
    jge .L_tail3
.L_vec3:
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd (%r12,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .L_vec3

.L_tail3:
    cmpq %rdi, %rax
    jge .L_step4
.L_sca3:
    vmovsd (%r11,%rax,8), %xmm2
    vaddsd (%r12,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    addq $1, %rax
    cmpq %rdi, %rax
    jl .L_sca3

    # -----------------------------------------------------------------
    # Step 4:  w[i] += alpha * sum_j A[i][j] * x[j]
    # (u1, u2, v2 and z are no longer needed, so those registers are
    #  free here)
    # -----------------------------------------------------------------
.L_step4:
    movq %rdi, %r12              /* r12 = n */
    leaq (,%rdi,8), %rcx         /* rcx = row stride 8*n */
    movq %rdi, %rax
    andq $-16, %rax
    movq %rax, %r15              /* r15 = n & -16 */
    movq %rdi, %rax
    andq $-4, %rax
    movq %rax, %r9               /* r9  = n & -4  */

    movq %r12, %r14              /* rows remaining */
    movq %rsi, %r13              /* current row of A */

.L_row4:
    vxorpd %ymm2, %ymm2, %ymm2   /* accumulators */
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %xmm7, %xmm7, %xmm7

    xorl %eax, %eax
    cmpq %r15, %rax
    jge .L_4vec
.L_16vec:
    vmovupd (%r13,%rax,8), %ymm8
    vmulpd (%r11,%rax,8), %ymm8, %ymm8
    vaddpd %ymm8, %ymm2, %ymm2

    vmovupd 32(%r13,%rax,8), %ymm8
    vmulpd 32(%r11,%rax,8), %ymm8, %ymm8
    vaddpd %ymm8, %ymm3, %ymm3

    vmovupd 64(%r13,%rax,8), %ymm8
    vmulpd 64(%r11,%rax,8), %ymm8, %ymm8
    vaddpd %ymm8, %ymm4, %ymm4

    vmovupd 96(%r13,%rax,8), %ymm8
    vmulpd 96(%r11,%rax,8), %ymm8, %ymm8
    vaddpd %ymm8, %ymm5, %ymm5

    addq $16, %rax
    cmpq %r15, %rax
    jl .L_16vec

.L_4vec:
    cmpq %r9, %rax
    jge .L_scal4
.L_4loop:
    vmovupd (%r13,%rax,8), %ymm8
    vmulpd (%r11,%rax,8), %ymm8, %ymm8
    vaddpd %ymm8, %ymm6, %ymm6
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_4loop

.L_scal4:
    cmpq %r12, %rax
    jge .L_red4
.L_scal4loop:
    vmovsd (%r13,%rax,8), %xmm8
    vmulsd (%r11,%rax,8), %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    addq $1, %rax
    cmpq %r12, %rax
    jl .L_scal4loop

.L_red4:
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2   /* 4 partial sums */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2   /* 2 partial sums */
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2   /* one sum */
    vaddsd %xmm7, %xmm2, %xmm2   /* plus scalar tail */

    vmulsd %xmm0, %xmm2, %xmm2   /* alpha * d */
    vaddsd (%r10), %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    addq $8, %r10                /* next w element */

    addq %rcx, %r13              /* next row of A */
    decq %r14
    jnz .L_row4

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemver, .-gemver
