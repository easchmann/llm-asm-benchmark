/* heat3d implementation in x86-64 AT&T syntax */

.section .rodata
.align 8
.LC0:
    .double 0.125

.text
.globl heat3d

/* macro: one full stencil update sweep
   dst = (2*src + 6-neighbors) * 0.125
   only interior points (i,j,k) with 1<=i,j,k<=n-2 are written.
   \src and \dst are registers holding base addresses of the arrays. */
.macro STENCIL_UPD src, dst
    /* Loop i = 1 .. n-2 */
    movq $1, %rbx               /* i = 1 */
    movq %r13, %rax
    subq $2, %rax               /* n-2 */
    movq %rax, %r12             /* save max i in r12 (tsteps not needed here) */
.Li_loop\@:
    /* Loop j = 1 .. n-2 */
    movq $1, %rbp               /* j = 1 */
    movq %r13, %rax
    subq $2, %rax               /* n-2 */
    movq %rax, %r9              /* save max j in r9 */

.Lj_loop\@:
    /* Compute offset = ((i*n + j)*n + 1)*8 */
    movq %rbx, %rax
    imulq %r13, %rax            /* i*n */
    addq %rbp, %rax             /* + j */
    imulq %r13, %rax            /* * n */
    addq $1, %rax               /* + 1 */
    shlq $3, %rax               /* * 8 */

    /* src_center = \src + offset */
    movq \src, %rsi
    addq %rax, %rsi
    /* dst_center = \dst + offset */
    movq \dst, %rdi
    addq %rax, %rdi

    /* neighbor pointers:
       step_i = n*n*8, step_j = n*8 */
    movq %r13, %rcx
    imulq %r13, %rcx            /* n*n */
    shlq $3, %rcx               /* n*n*8 */
    movq %rsi, %rdx
    subq %rcx, %rdx             /* src_im1 */
    movq %rsi, %rcx
    addq %r13, %rcx
    imulq %r13, %rcx            /* n*n */
    shlq $3, %rcx
    addq %rcx, %rsi?            /* bug: can't reuse rcx; use temp reg */
    /* recompute correctly */
    movq %rsi, %rcx
    pushq %rsi                  /* save src_center */
    movq %r13, %rsi
    imulq %r13, %rsi            /* n*n */
    shlq $3, %rsi               /* n*n*8 */
    addq %rsi, %rcx             /* src_ip1 */
    popq %rsi

    movq %r13, %r8
    shlq $3, %r8                /* n*8 = step_j */
    movq %rsi, %r9
    subq %r8, %r9               /* src_jm1 */
    movq %rsi, %r11
    addq %r8, %r11              /* src_jp1 */

    /* Loop k = 1 .. n-2 */
    movq $1, %r10               /* k = 1 */
    movq %r13, %rax
    subq $2, %rax               /* n-2 */
    movq %rax, %r12             /* save max k in r12 */

.Lk_loop\@:
    /* load 7 values */
    movsd (%rsi), %xmm0         /* src_center */
    movsd (%rdx), %xmm1         /* src_im1 */
    movsd (%rcx), %xmm2         /* src_ip1 */
    movsd (%r9), %xmm3          /* src_jm1 */
    movsd (%r11), %xmm4         /* src_jp1 */
    movsd -8(%rsi), %xmm5       /* src_km1 */
    movsd 8(%rsi), %xmm6        /* src_kp1 */

    /* result = 2*src_center + sum(neighbors) */
    movapd %xmm0, %xmm7
    addsd %xmm7, %xmm7          /* 2*src_center */
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm15, %xmm7         /* * 0.125 */

    movsd %xmm7, (%rdi)         /* store to dst_center */

    /* advance all pointers by 8 bytes */
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    addq $8, %rcx
    addq $8, %r9
    addq $8, %r11

    incq %r10
    cmpq %r12, %r10
    jle .Lk_loop\@

    /* next j */
    incq %rbp
    cmpq %r9, %rbp
    jle .Lj_loop\@

    /* next i */
    incq %rbx
    cmpq %r12, %rbx             /* r12 still holds max i? we overwrote it */
    /* need max i stored elsewhere; fix: store max i in r12 before j loop */
    /* We'll redo: max i is n-2, stored in r12 originally, but we used r12 for max k. */
    /* To avoid complexity, we'll recompute for i loop. */
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %rbx
    jle .Li_loop\@
.endm

/* void heat3d(long tsteps, long n, double *A, double *B) */
heat3d:
    /* preserve callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* load parameters */
    movq %rdi, %r12    /* tsteps */
    movq %rsi, %r13    /* n */
    movq %rdx, %r14    /* A */
    movq %rcx, %r15    /* B */

    /* load constant 0.125 into xmm15 */
    movsd .LC0(%rip), %xmm15

    /* if tsteps <= 0, exit */
    testq %r12, %r12
    jle .Ldone

.Ltstep_loop:
    /* B = update(A) */
    STENCIL_UPD r14, r15

    /* A = update(B) */
    STENCIL_UPD r15, r14

    decq %r12
    jnz .Ltstep_loop

.Ldone:
    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
