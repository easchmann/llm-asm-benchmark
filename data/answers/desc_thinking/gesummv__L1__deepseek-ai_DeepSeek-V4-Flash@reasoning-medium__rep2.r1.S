.text
.globl gesummv
.type gesummv, @function
gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12               /* n */
    mov %rsi, %r13               /* A */
    mov %rdx, %r14               /* B */
    mov %rcx, %r15               /* tmp */
    mov %r8, %rbx                /* x */
    mov %r9, %rbp                /* y */
    /* alpha and beta remain in xmm0, xmm1 */

    xor %r10, %r10               /* i = 0 */

.Li_loop:
    cmp %r12, %r10
    jge .Ldone

    vxorpd %ymm2, %ymm2, %ymm2   /* sumA = 0 */
    vxorpd %ymm3, %ymm3, %ymm3   /* sumB = 0 */

    /* r11 = n & ~3 */
    mov %r12, %rax
    and $-4, %rax
    mov %rax, %r11

    xor %r8, %r8                 /* j = 0 */

    test %r11, %r11
    je .Lscalar_loop

    /* vector loop count = r11 / 4 */
    mov %r11, %rcx
    shr $2, %rcx

.Lvector_loop:
    vmovupd (%rbx,%r8,8), %ymm4   /* x[j..j+3] */
    vmovupd (%r13,%r8,8), %ymm5   /* A[i][j..j+3] */
    vmulpd %ymm4, %ymm5, %ymm5    /* A*x */
    vaddpd %ymm5, %ymm2, %ymm2    /* sumA += A*x */

    vmovupd (%r14,%r8,8), %ymm5   /* B[i][j..j+3] */
    vmulpd %ymm4, %ymm5, %ymm5    /* B*x */
    vaddpd %ymm5, %ymm3, %ymm3    /* sumB += B*x */

    add $4, %r8
    dec %rcx
    jne .Lvector_loop

    /* reduce ymm2 to xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* reduce ymm3 to xmm3 */
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Lscalar_loop:
    cmp %r12, %r8
    jge .Lrow_done

    vmovsd (%rbx,%r8,8), %xmm4    /* x[j] */
    vmovsd (%r13,%r8,8), %xmm5    /* A[i][j] */
    vmulsd %xmm4, %xmm5, %xmm5    /* A*x */
    vaddsd %xmm5, %xmm2, %xmm2    /* sumA += A*x */

    vmovsd (%r14,%r8,8), %xmm5    /* B[i][j] */
    vmulsd %xmm4, %xmm5, %xmm5    /* B*x */
    vaddsd %xmm5, %xmm3, %xmm3    /* sumB += B*x */

    inc %r8
    jmp .Lscalar_loop

.Lrow_done:
    vmovsd %xmm2, (%r15,%r10,8)   /* tmp[i] = sumA */

    /* y[i] = alpha*tmp[i] + beta*sumB */
    vmulsd %xmm0, %xmm2, %xmm4    /* alpha * sumA */
    vmulsd %xmm1, %xmm3, %xmm5    /* beta * sumB */
    vaddsd %xmm5, %xmm4, %xmm4    /* sum */
    vmovsd %xmm4, (%rbp,%r10,8)   /* y[i] = ... */

    inc %r10
    lea (%r13,%r12,8), %r13       /* advance to next row of A */
    lea (%r14,%r12,8), %r14       /* advance to next row of B */
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size gesummv, .-gesummv
