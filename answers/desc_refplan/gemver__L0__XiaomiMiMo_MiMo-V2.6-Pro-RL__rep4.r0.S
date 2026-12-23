/* gemver (PolyBench/2MM style kernel) for x86-64 Linux, GNU assembler.
 *
 * System V AMD64 ABI arguments:
 *   n %rdi, alpha %xmm0, beta %xmm1, A %rsi, u1 %rdx, v1 %rcx,
 *   u2 %r8, v2 %r9, w/x/y/z on the stack.
 *
 * Register map (no calls, so caller-saved registers are safe to keep live):
 *   rdi = n (permanent)   rsi = A base (permanent)   rdx = n & ~3 = vector length
 *   xmm0 = alpha          xmm1 = beta (both permanent)
 *   r13 = pointer to the current row of A, r14 = row index, r15 = column index
 *   rax = row offset in elements (i*n), advanced by n every row
 *
 * Stack layout after the 5 pushes: 48(%rsp)=w, 56(%rsp)=x, 64(%rsp)=y, 72(%rsp)=z.
 * The pointers are reloaded from those slots when a loop needs them.
 */

        .text

        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* w in 48(%rsp), x in 56(%rsp), y in 64(%rsp), z in 72(%rsp) */

        movq    %rdx, %r10              /* r10 = u1, only needed by loop 1 */
        movq    %rdi, %rdx
        andq    $-4, %rdx               /* rdx = n & ~3 (number of 4-wide vectors) */

        /* ============================================================
           1) A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
           ============================================================ */
        xorl    %r14d, %r14d            /* i = 0 */
        xorl    %eax, %eax              /* rax = i*n */
.L1_row:
        cmpq    %rdi, %r14
        jge     .L1_done

        leaq    (%rsi,%rax,8), %r13     /* r13 = &A[i*n] */
        addq    %rdi, %rax              /* offset of the next row */

        vbroadcastsd (%r10,%r14,8), %ymm6       /* u1[i] */
        vbroadcastsd (%r8,%r14,8),  %ymm7       /* u2[i] */

        xorl    %r15d, %r15d            /* j = 0 */
.L1_vec:
        cmpq    %rdx, %r15
        jge     .L1_tail
        vmovupd (%r13,%r15,8), %ymm4            /* A row */
        vmovupd (%rcx,%r15,8), %ymm2            /* v1[j..] */
        vmulpd  %ymm6, %ymm2, %ymm5             /* u1[i] * v1[j] */
        vmovupd (%r9,%r15,8),  %ymm2            /* v2[j..] */
        vmulpd  %ymm7, %ymm2, %ymm2             /* u2[i] * v2[j] */
        vaddpd  %ymm5, %ymm4, %ymm4             /* A + u1v1 */
        vaddpd  %ymm2, %ymm4, %ymm4             /* A + u1v1 + u2v2 */
        vmovupd %ymm4, (%r13,%r15,8)
        addq    $4, %r15
        jmp     .L1_vec

.L1_tail:
        cmpq    %rdi, %r15
        jge     .L1_next
        vmovsd  (%r10,%r14,8), %xmm2            /* u1[i] */
        vmovsd  (%r8,%r14,8),  %xmm3            /* u2[i] */
.L1_tail_loop:
        vmovsd  (%r13,%r15,8), %xmm4
        vmovsd  (%rcx,%r15,8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5             /* u1[i] * v1[j] */
        vaddsd  %xmm5, %xmm4, %xmm4             /* A + u1v1 */
        vmovsd  (%r9,%r15,8),  %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5             /* u2[i] * v2[j] */
        vaddsd  %xmm5, %xmm4, %xmm4             /* A + u1v1 + u2v2 */
        vmovsd  %xmm4, (%r13,%r15,8)
        incq    %r15
        cmpq    %rdi, %r15
        jl      .L1_tail_loop
.L1_next:
        incq    %r14
        jmp     .L1_row
.L1_done:

        /* ============================================================
           2) x[i] += beta * A[j*n+i] * y[j]
              row-wise:  for every row j of A:  x[*] += (beta*A[j][*]) * y[j]
              the additions into x[i] happen in j order, as in the C code.
           ============================================================ */
        movq    56(%rsp), %r10                  /* r10 = x */
        movq    64(%rsp), %rbx                  /* rbx = y */
        vbroadcastsd %xmm1, %ymm5               /* ymm5 = beta */
        xorl    %r14d, %r14d                    /* r14 = row j of A */
        xorl    %eax, %eax                      /* rax = j*n */
.L2_row:
        cmpq    %rdi, %r14
        jge     .L2_done

        leaq    (%rsi,%rax,8), %r13
        addq    %rdi, %rax

        vbroadcastsd (%rbx,%r14,8), %ymm4       /* ymm4 = y[j] */

        xorl    %r15d, %r15d
.L2_vec:
        cmpq    %rdx, %r15
        jge     .L2_tail
        vmovupd (%r13,%r15,8), %ymm2            /* A[j*n + i..] */
        vmulpd  %ymm5, %ymm2, %ymm2             /* beta * A */
        vmulpd  %ymm4, %ymm2, %ymm3             /* (beta*A) * y[j] */
        vmovupd (%r10,%r15,8), %ymm2            /* x */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r10,%r15,8)
        addq    $4, %r15
        jmp     .L2_vec

.L2_tail:
        cmpq    %rdi, %r15
        jge     .L2_next
.L2_tail_loop:
        vmovsd  (%r13,%r15,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3             /* beta * A */
        vmulsd  (%rbx,%r14,8), %xmm3, %xmm3     /* (beta*A) * y[j] */
        vmovsd  (%r10,%r15,8), %xmm2
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r15,8)
        incq    %r15
        cmpq    %rdi, %r15
        jl      .L2_tail_loop
.L2_next:
        incq    %r14
        jmp     .L2_row
.L2_done:

        /* ============================================================
           3) x[i] += z[i]
           ============================================================ */
        movq    72(%rsp), %r12                  /* r12 = z */
        xorl    %r15d, %r15d
.L3_vec:
        cmpq    %rdx, %r15
        jge     .L3_tail
        vmovupd (%r12,%r15,8), %ymm2
        vmovupd (%r10,%r15,8), %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r10,%r15,8)
        addq    $4, %r15
        jmp     .L3_vec

.L3_tail:
        cmpq    %rdi, %r15
        jge     .L4_init
.L3_tail_loop:
        vmovsd  (%r12,%r15,8), %xmm2
        vmovsd  (%r10,%r15,8), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%r15,8)
        incq    %r15
        cmpq    %rdi, %r15
        jl      .L3_tail_loop

        /* ============================================================
           4) w[i] += alpha * sum_j A[i*n+j] * x[j]
           ============================================================ */
.L4_init:
        movq    48(%rsp), %r11                  /* r11 = w */
        xorl    %r14d, %r14d
        xorl    %eax, %eax
.L4_row:
        cmpq    %rdi, %r14
        jge     .L4_done

        leaq    (%rsi,%rax,8), %r13
        addq    %rdi, %rax

        vxorpd  %ymm5, %ymm5, %ymm5            /* accumulator 0 */
        vxorpd  %ymm6, %ymm6, %ymm6            /* accumulator 1 */
        xorl    %r15d, %r15d
.L4_vec:
        cmpq    %rdx, %r15
        jge     .L4_reduce
        vmovupd (%r13,%r15,8), %ymm2
        vmovupd (%r10,%r15,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $4, %r15
        cmpq    %rdx, %r15
        jge     .L4_reduce
        vmovupd (%r13,%r15,8), %ymm2
        vmovupd (%r10,%r15,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        addq    $4, %r15
        jmp     .L4_vec

.L4_reduce:
        vaddpd      %ymm6, %ymm5, %ymm5
        vextractf128 $1, %ymm5, %xmm3
        vaddpd      %xmm3, %xmm5, %xmm3         /* (l0+l2, l1+l3) */
        vpermilpd   $1, %xmm3, %xmm4
        vaddsd      %xmm4, %xmm3, %xmm2         /* xmm2 = sum of the 4 lanes */
        vxorpd      %xmm3, %xmm3, %xmm3         /* scalar tail accumulator */
        cmpq        %rdi, %r15
        jge         .L4_add
.L4_tail_loop:
        vmovsd      (%r13,%r15,8), %xmm4
        vmulsd      (%r10,%r15,8), %xmm4, %xmm4
        vaddsd      %xmm4, %xmm3, %xmm3
        incq        %r15
        cmpq        %rdi, %r15
        jl          .L4_tail_loop
.L4_add:
        vaddsd      %xmm3, %xmm2, %xmm2         /* full dot product */
        vmulsd      %xmm0, %xmm2, %xmm2         /* alpha * dot */
        vmovsd      (%r11,%r14,8), %xmm3
        vaddsd      %xmm2, %xmm3, %xmm3
        vmovsd      %xmm3, (%r11,%r14,8)
        incq        %r14
        jmp         .L4_row

.L4_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
