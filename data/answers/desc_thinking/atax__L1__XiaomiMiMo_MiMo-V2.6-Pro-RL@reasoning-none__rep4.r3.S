        .text
        .globl  atax
        .type   atax, @function

atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          /* r12 = m */
        movq    %rsi, %r13          /* r13 = n */
        movq    %rdx, %r14          /* r14 = A */
        movq    %rcx, %r15          /* r15 = x */
        movq    %r8,  %rbx          /* rbx = y */
        movq    %r9,  %rbp          /* rbp = tmp */

        /* ---- zero out y[0 .. n-1] ---- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rbx, %rdi
        movq    %r13, %rcx
        movq    %rcx, %rax
        shrq    $2, %rax            /* n / 4 */
        jz      .Lzero_tail
.Lzero_v:
        vmovdqu %ymm0, (%rdi)       /* 4 doubles */
        addq    $32, %rdi
        decq    %rax
        jnz     .Lzero_v
.Lzero_tail:
        movq    %rcx, %rax
        andq    $3, %rax            /* n % 4 */
        jz      .Lzero_done
.Lzero_s:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_s
.Lzero_done:

        xorq    %r8, %r8            /* i = 0 */

.Lrow:
        cmpq    %r12, %r8
        jge     .Ldone

        /* row_ptr = &A[i][0] */
        movq    %r8, %rax
        imulq   %r13, %rax
        leaq    (%r14,%rax,8), %r10 /* r10 = &A[i][0] */

        /* ---- tmp[i] = sum_j A[i][j] * x[j] ---- */
        vpxor   %ymm0, %ymm0, %ymm0  /* vector accumulator (4 lanes) */
        xorpd   %xmm3, %xmm3          /* scalar tail accumulator */

        movq    %r13, %rcx
        movq    %rcx, %rax
        shrq    $2, %rax            /* n / 4 */
        jz      .Ldot_tail
        movq    %r10, %rdi
        movq    %r15, %r9
.Ldot_v:
        vmovups (%rdi), %ymm1
        vmovups (%r9),  %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rdi
        addq    $32, %r9
        decq    %rax
        jnz     .Ldot_v

.Ldot_tail:
        movq    %r13, %rax
        andq    $3, %rax            /* n % 4 remaining */
        jz      .Ldot_reduce
        movq    %r13, %rcx
        andq    $-4, %rcx           /* offset of tail */
        leaq    (%r10,%rcx,8), %rdi
        leaq    (%r15,%rcx,8), %r9
.Ldot_s:
        vmovsd  (%rdi), %xmm1
        vmovsd  (%r9),  %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    $8, %rdi
        addq    $8, %r9
        decq    %rax
        jnz     .Ldot_s

.Ldot_reduce:
        /* reduce ymm0 (4 doubles) to scalar in xmm0[0] */
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [L2, L3] */
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [L0+L2, L1+L3, ...] */
        vpermilpd $1, %xmm0, %xmm1      /* xmm1[0] = xmm0[1] */
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = L0+L1+L2+L3 */
        vaddsd  %xmm3, %xmm0, %xmm0     /* + tail scalar sum */

        vmovsd  %xmm0, (%rbp,%r8,8)     /* tmp[i] = sum */

        /* ---- y[j] += A[i][j] * tmp[i] ---- */
        vbroadcastsd %xmm0, %ymm2       /* ymm2 = [t, t, t, t] */

        movq    %r13, %rcx
        movq    %rcx, %rax
        shrq    $2, %rax
        jz      .Ly_tail
        movq    %r10, %rdi
        movq    %rbx, %r9
.Ly_v:
        vmovups (%rdi), %ymm1
        vmovups (%r9),  %ymm0
        vmulpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovups %ymm0, (%r9)
        addq    $32, %rdi
        addq    $32, %r9
        decq    %rax
        jnz     .Ly_v

.Ly_tail:
        movq    %r13, %rax
        andq    $3, %rax
        jz      .Lrow_next
        movq    %r13, %rcx
        andq    $-4, %rcx
        leaq    (%r10,%rcx,8), %rdi
        leaq    (%rbx,%rcx,8), %r9
.Ly_s:
        vmovsd  (%rdi), %xmm1
        vmovsd  (%r9),  %xmm0
        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %rdi
        addq    $8, %r9
        decq    %rax
        jnz     .Ly_s

.Lrow_next:
        incq    %r8
        jmp     .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax
