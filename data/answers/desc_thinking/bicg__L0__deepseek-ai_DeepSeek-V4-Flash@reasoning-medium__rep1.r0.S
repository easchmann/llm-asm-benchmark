.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save parameters to callee-saved registers */
    movq %rdi, %rbx          /* m */
    movq %rsi, %r12          /* n */
    movq %rdx, %r13          /* A */
    movq %rcx, %r14          /* s */
    movq %r8, %r15           /* q */
    movq %r9, %rbp           /* p */
    movq 56(%rsp), %r9       /* r (pushed 5 regs + saved rbp: offset 56) */

    /* Zero the s array */
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax          /* j = 0 */
.Lzero_loop:
    cmpq %rbx, %rax
    jge .Lzero_done
    leaq 4(%rax), %rcx
    cmpq %rbx, %rcx
    ja .Lzero_scalar
    vmovupd %ymm0, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lzero_loop
.Lzero_scalar:
    movsd %xmm0, (%r14,%rax,8)
    incq %rax
    jmp .Lzero_loop
.Lzero_done:

    /* Main loop over rows i = 0..n-1 */
    xorq %r8, %r8            /* i = 0 */
    movq %r13, %r11          /* row_ptr = A */
.Lrow_loop:
    cmpq %r12, %r8
    jge .Lloop_end

    /* broadcast r[i] to ymm4 */
    vbroadcastsd (%r9,%r8,8), %ymm4

    /* accumulators for q[i] */
    vxorpd %ymm5, %ymm5, %ymm5   /* vector sum */
    vxorpd %xmm6, %xmm6, %xmm6   /* scalar remainder */

    xorq %r10, %r10          /* j = 0 */
.Linner_loop:
    cmpq %rbx, %r10
    jge .Linner_done
    /* check if at least 4 elements left */
    movq %rbx, %rax
    subq %r10, %rax
    cmpq $4, %rax
    jl .Linner_scalar

    /* Vectorized: process 4 doubles */
    vmovupd (%r11,%r10,8), %ymm0    /* A[i][j] */
    vmovupd (%rbp,%r10,8), %ymm1    /* p[j]   */

    /* q: ymm5 += A * p */
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd %ymm5, %ymm2, %ymm5

    /* s[j] += r[i] * A[i][j] */
    vmulpd %ymm0, %ymm4, %ymm2
    vmovupd (%r14,%r10,8), %ymm1
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)

    addq $4, %r10
    jmp .Linner_loop

.Linner_scalar:
    /* Handle remaining 0-3 elements scalar-wise */
    cmpq %rbx, %r10
    jge .Linner_done
    /* q_scalar += A * p */
    movsd (%r11,%r10,8), %xmm0
    movsd (%rbp,%r10,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm6

    /* s[j] += r[i] * A */
    movsd (%r9,%r8,8), %xmm2         /* r[i] */
    movsd (%r11,%r10,8), %xmm3       /* A */
    mulsd %xmm2, %xmm3
    movsd (%r14,%r10,8), %xmm2       /* s[j] */
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r14,%r10,8)

    incq %r10
    jmp .Linner_scalar

.Linner_done:
    /* Horizontal sum of vector accumulator ymm5 -> low double in xmm5 */
    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vpermilpd $1, %xmm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5

    /* Add scalar remainder */
    vaddsd %xmm6, %xmm5, %xmm5

    /* Store q[i] */
    movsd %xmm5, (%r15,%r8,8)

    /* Advance row pointer by m and increment i */
    addq %rbx, %r11
    incq %r8
    jmp .Lrow_loop

.Lloop_end:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg
