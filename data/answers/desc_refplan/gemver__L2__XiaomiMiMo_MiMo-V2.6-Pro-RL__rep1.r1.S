/* void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 *  A = A + u1*v1^T + u2*v2^T
 *  x = x + beta * A^T * y + z
 *  w = w + alpha * A * x
 */

    .text
    .p2align 4
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* stack arguments: return address plus 5 pushes = 40 bytes,
       so w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp) */
    movq 48(%rsp), %r10          /* w */
    movq 56(%rsp), %r11          /* x */
    movq 64(%rsp), %rbx          /* y */
    movq 72(%rsp), %r12          /* z */

    movq %rdi, %r15
    andq $-4, %r15               /* r15 = n & -4  (4-wide body bound) */

    /* ================================================================
       Step 1:  A = A + u1*v1^T + u2*v2^T
       ================================================================ */
    xorq %r14, %r14              /* row index i */
    movq %rsi, %r13              /* r13 = &A[i][0] */
.L1_rows:
    cmpq %rdi, %r14
    jge .L1_done

    vbroadcastsd (%rdx,%r14,8), %ymm2     /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3      /* u2[i] */

    xorq %rax, %rax
    cmpq %r15, %rax
    jge .L1_tail
    .p2align 4
.L1_vec:
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5          /* v1[j] */
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rax,8), %ymm5           /* v2[j] */
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .L1_vec

.L1_tail:
    cmpq %rdi, %rax
    jge .L1_next
    vmovsd (%r13,%rax,8), %xmm4
    vmovsd (%rcx,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .L1_tail

.L1_next:
    leaq (%r13,%rdi,8), %r13
    incq %r14
    jmp .L1_rows
.L1_done:

    /* ================================================================
       Step 2:  x += beta * A^T * y   (uses the updated A)
                x[c] += (beta*y[r]) * A[r][c]
       ================================================================ */
    movq %rsi, %r13
    xorq %r14, %r14
.L2_rows:
    cmpq %rdi, %r14
    jge .L2_done

    vmulsd (%rbx,%r14,8), %xmm1, %xmm2   /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm2

    xorq %rax, %rax
    cmpq %r15, %rax
    jge .L2_tail
    .p2align 4
.L2_vec:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .L2_vec

.L2_tail:
    cmpq %rdi, %rax
    jge .L2_next
    vmovsd (%r11,%rax,8), %xmm3
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%rax,8)
    incq %rax
    jmp .L2_tail

.L2_next:
    leaq (%r13,%rdi,8), %r13
    incq %r14
    jmp .L2_rows
.L2_done:

    /* ================================================================
       Step 3:  x += z
       ================================================================ */
    xorq %rax, %rax
    cmpq %r15, %rax
    jge .L3_tail
    .p2align 4
.L3_vec:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .L3_vec

.L3_tail:
    cmpq %rdi, %rax
    jge .L3_done
    vmovsd (%r11,%rax,8), %xmm2
    vaddsd (%r12,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    incq %rax
    jmp .L3_tail
.L3_done:

    /* ================================================================
       Step 4:  w += alpha * (A * x)  (uses the updated A and x)

       Note: VEX-encoded scalar ops (vaddsd etc.) zero the destination
       bits above bit 63, so the vector accumulators must be fully
       reduced before any scalar accumulation touches the registers.
       ================================================================ */
    movq %r15, %rcx
    andq $-8, %rcx               /* rcx = n & -8  (8-wide body bound) */

    movq %rsi, %r13
    xorq %r14, %r14
.L4_rows:
    cmpq %rdi, %r14
    jge .L4_done

    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    xorq %rax, %rax

    cmpq %rcx, %rax
    jge .L4_vec4
    .p2align 4
.L4_vec8:
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd 32(%r13,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    addq $8, %rax
    cmpq %rcx, %rax
    jl .L4_vec8

.L4_vec4:
    cmpq %r15, %rax
    jge .L4_reduce
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    addq $4, %rax

.L4_reduce:
    /* horizontal sum of the vector accumulators into %xmm2[0] */
    vaddpd %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    /* scalar tail accumulates into vector lane 0 only */
.L4_scalar:
    cmpq %rdi, %rax
    jge .L4_update
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r11,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    incq %rax
    jmp .L4_scalar

.L4_update:
    vmulsd %xmm0, %xmm2, %xmm2           /* alpha * dot */
    vaddsd (%r10,%r14,8), %xmm2, %xmm2   /* w[i] += ... */
    vmovsd %xmm2, (%r10,%r14,8)

    leaq (%r13,%rdi,8), %r13
    incq %r14
    jmp .L4_rows
.L4_done:

    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
