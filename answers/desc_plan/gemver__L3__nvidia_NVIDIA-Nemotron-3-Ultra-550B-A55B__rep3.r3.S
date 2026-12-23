/* gemver.S - AVX2 implementation of the gemver kernel */

.globl gemver
.type gemver, @function

gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save register arguments into callee-saved registers */
    movq    %rdi, %rbx        /* n */
    movq    %rsi, %r12        /* A */
    movq    %rdx, %r13        /* u1 */
    movq    %rcx, %r14        /* v1 */
    movq    %r8,  %r15        /* u2 */
    /* %r9 = v2 (caller-saved, keep in register) */

    /* Load stack arguments (w, x, y, z) - offsets after 6 pushes (48 bytes) */
    movq    56(%rsp), %rdi    /* w */
    movq    64(%rsp), %rsi    /* x */
    movq    72(%rsp), %rdx    /* y */
    movq    80(%rsp), %rcx    /* z */

    /* Preserve z in %rbp for later use */
    movq    %rcx, %rbp

    /* Compute row stride in bytes: N_BYTES = n * 8 */
    leaq    (,%rbx,8), %r11

    /* ROW_PTR = A (start of current row) */
    movq    %r12, %r10

    /* ------------------------------------------------------------------ */
    /* Step 1: A += u1*v1^T + u2*v2^T                                      */
    /* ------------------------------------------------------------------ */
    xorl    %eax, %eax                    /* i = 0 */
.Lstep1_outer:
    /* Broadcast u1[i] and u2[i] to YMM2, YMM3 */
    vmovsd  (%r13,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovsd  (%r15,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* Vector limit = n & ~3 */
    movq    %rbx, %rcx
    andq    $-4, %rcx

    xorq    %r8, %r8                      /* j = 0 */
.Lstep1_vec:
    cmpq    %rcx, %r8
    jge     .Lstep1_rem

    vmovupd (%r14,%r8,8), %ymm4           /* v1[j..j+3] */
    vmovupd (%r9,%r8,8),  %ymm5           /* v2[j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4           /* u1[i] * v1 */
    vmulpd  %ymm3, %ymm5, %ymm5           /* u2[i] * v2 */
    vaddpd  %ymm5, %ymm4, %ymm4           /* sum of outer products */
    vmovupd (%r10,%r8,8), %ymm6           /* A[i, j..j+3] */
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r10,%r8,8)           /* store back */
    addq    $4, %r8
    jmp     .Lstep1_vec

.Lstep1_rem:
    cmpq    %rbx, %r8
    jge     .Lstep1_outer_next

    vmovsd  (%r14,%r8,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%r8,8),  %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r10,%r8,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r8,8)
    addq    $1, %r8
    jmp     .Lstep1_rem

.Lstep1_outer_next:
    addq    %r11, %r10                    /* ROW_PTR += n*8 */
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lstep1_outer

    /* ------------------------------------------------------------------ */
    /* Step 2: x += z + beta * A^T * y                                     */
    /* ------------------------------------------------------------------ */
    /* Restore z to %rcx */
    movq    %rbp, %rcx

    /* Vectorized x += z (use YMM3, YMM4 to preserve XMM0/XMM1) */
    movq    %rbx, %rax
    andq    $-4, %rax                     /* vector limit in %rax */
    xorq    %r8, %r8
.Lstep2_xz_vec:
    cmpq    %rax, %r8
    jge     .Lstep2_xz_rem
    vmovupd (%rsi,%r8,8), %ymm3           /* x */
    vmovupd (%rcx,%r8,8), %ymm4           /* z */
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%r8,8)
    addq    $4, %r8
    jmp     .Lstep2_xz_vec

.Lstep2_xz_rem:
    cmpq    %rbx, %r8
    jge     .Lstep2_xz_done
    vmovsd  (%rsi,%r8,8), %xmm3           /* x */
    vmovsd  (%rcx,%r8,8), %xmm4           /* z */
    vaddsd  %xmm4, %xmm3, %xmm3           /* x + z */
    vmovsd  %xmm3, (%rsi,%r8,8)
    addq    $1, %r8
    jmp     .Lstep2_xz_rem

.Lstep2_xz_done:
    /* Broadcast beta to YMM2 (keep XMM1 for beta scalar) */
    vbroadcastsd %xmm1, %ymm2

    /* Reset ROW_PTR = A */
    movq    %r12, %r10
    xorl    %eax, %eax                    /* i = 0 */

.Lstep2_outer:
    /* Load y[i] and broadcast to YMM3 */
    vmovsd  (%rdx,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    /* ymm3 = beta * y[i] */
    vmulpd  %ymm2, %ymm3, %ymm3

    /* Vector limit */
    movq    %rbx, %rcx
    andq    $-4, %rcx

    xorq    %r8, %r8
.Lstep2_vec:
    cmpq    %rcx, %r8
    jge     .Lstep2_rem
    vmovupd (%r10,%r8,8), %ymm4           /* A[i, j..j+3] */
    vmulpd  %ymm3, %ymm4, %ymm4           /* beta * y[i] * A */
    vmovupd (%rsi,%r8,8), %ymm5           /* x[j..j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%r8,8)
    addq    $4, %r8
    jmp     .Lstep2_vec

.Lstep2_rem:
    cmpq    %rbx, %r8
    jge     .Lstep2_outer_next
    vmovsd  (%r10,%r8,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rsi,%r8,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi,%r8,8)
    addq    $1, %r8
    jmp     .Lstep2_rem

.Lstep2_outer_next:
    addq    %r11, %r10
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lstep2_outer

    /* ------------------------------------------------------------------ */
    /* Step 3: w += alpha * A * x                                          */
    /* ------------------------------------------------------------------ */
    /* Reset ROW_PTR = A */
    movq    %r12, %r10
    xorl    %eax, %eax                    /* i = 0 */

.Lstep3_outer:
    /* Use YMM1 as accumulator (beta no longer needed) */
    vxorpd  %ymm1, %ymm1, %ymm1           /* accumulator = 0 */

    /* Vector limit */
    movq    %rbx, %rcx
    andq    $-4, %rcx

    xorq    %r8, %r8
.Lstep3_vec:
    cmpq    %rcx, %r8
    jge     .Lstep3_hsum
    vmovupd (%r10,%r8,8), %ymm2           /* A[i, j..j+3] */
    vmovupd (%rsi,%r8,8), %ymm3           /* x[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm2           /* A * x */
    vaddpd  %ymm2, %ymm1, %ymm1           /* accumulate */
    addq    $4, %r8
    jmp     .Lstep3_vec

.Lstep3_hsum:
    /* Horizontal sum of YMM1 (4 doubles) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovq   %xmm1, %xmm2                  /* scalar sum in xmm2 */

    /* Remainder loop for non-multiple-of-4 columns */
    cmpq    %rbx, %r8
    jge     .Lstep3_scale
.Lstep3_rem_loop:
    vmovsd  (%r10,%r8,8), %xmm3
    vmovsd  (%rsi,%r8,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %r8
    cmpq    %rbx, %r8
    jl      .Lstep3_rem_loop

.Lstep3_scale:
    /* alpha is in XMM0 (preserved throughout) */
    vmulsd  %xmm0, %xmm2, %xmm2           /* alpha * sum */
    vmovsd  (%rdi,%rax,8), %xmm3          /* w[i] */
    vaddsd  %xmm3, %xmm2, %xmm2           /* w[i] + alpha*sum */
    vmovsd  %xmm2, (%rdi,%rax,8)

    addq    %r11, %r10
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lstep3_outer

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
