/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3D heat equation stencil, GNU as / AT&T syntax, System V x86-64.
 * For each timestep: B = stencil(A), then A = stencil(B), where
 *   stencil(X)(i,j,k) = 0.125*(X[i+1]-2X[i]+X[i-1])
 *                     + 0.125*(X[j+1]-2X[j]+X[j-1])
 *                     + 0.125*(X[k+1]-2X[k]+X[k-1])
 *                     + X[i]
 * Only interior elements (1..n-2 in each dimension) are written.
 *
 * Register usage:
 *   rbx = timestep counter        r13 = nB   = 8*n      (j-stride bytes)
 *   r12/r15 = A/B pointers        r11 = nnB  = 8*n*n    (i-stride bytes)
 *   r14 = n                       xmm8 = 0.125, xmm9 = 2.0
 * Per pass:  rax = current source element pointer (i,j,k),
 *            rsi = current destination element pointer,
 *            r8  = j-loop exit marker, r9 = i-loop exit marker,
 *            rdi = k counter, rcx/r10 = scratch.
 */
    .text
    .globl heat3d
    .type  heat3d, @function

heat3d:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    movsd .LC0(%rip), %xmm8           /* 0.125 */
    movsd .LC1(%rip), %xmm9           /* 2.0   */

    mov  %rdi, %rbx                   /* timestep counter */
    mov  %rsi, %r14                   /* n */
    shl  $3, %rsi
    mov  %rsi, %r13                   /* nB = 8*n */
    imul %r14, %rsi
    mov  %rsi, %r11                   /* nnB = 8*n*n */
    mov  %rdx, %r12                   /* A */
    mov  %rcx, %r15                   /* B */

.Lt_loop:
    /* pass 1: A -> B */
    lea  .Lret1(%rip), %r10
    push %r10
    jmp  .Lpass
.Lret1:
    xchg %r12, %r15                   /* pass 2: B -> A */
    lea  .Lret2(%rip), %r10
    push %r10
    jmp  .Lpass
.Lret2:
    xchg %r12, %r15                   /* r12 = A, r15 = B again */
    dec  %rbx
    jnz  .Lt_loop

    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

/*
 * One full sweep: interior of src (%r12) copied through the stencil
 * into interior of dst (%r15).  Returns via the address on the stack.
 */
.Lpass:
    /* p = &src(1,1,1) = src + nnB + nB + 8 */
    lea  (%r12,%r11), %rax
    add  %r13, %rax
    add  $8, %rax
    /* q = &dst(1,1,1) */
    lea  (%r15,%r11), %rsi
    add  %r13, %rsi
    add  $8, %rsi

    /* r9 = i-loop terminator: &src(n-1,1,1) */
    mov  %r14, %rcx
    sub  $2, %rcx
    imul %r11, %rcx                   /* (n-2)*nnB */
    lea  (%rax,%rcx), %r9

.Li_loop:                             /* here rax = &src(i,1,1) */
    /* r8 = row(i,n-2) marker: &src(i,n-2,n-1) */
    mov  %r14, %rcx
    sub  $2, %rcx
    imul %r13, %rcx                   /* (n-2)*nB */
    lea  -16(%rax,%rcx), %r8

.Lj_loop:                             /* here rax = &src(i,j,1) */
    mov  %r14, %rdi
    sub  $2, %rdi                     /* k iterations = n-2 */

.Lk_loop:
    movsd (%rax), %xmm1               /* C = A(i,j,k) */
    movapd %xmm1, %xmm2
    mulsd %xmm9, %xmm2                /* 2*C */

    /* i-direction term */
    lea  (%rax,%r11), %r10
    movsd (%r10), %xmm0               /* A(i+1,j,k) */
    subsd %xmm2, %xmm0                /* - 2C */
    mov  %rax, %r10
    sub  %r11, %r10
    movsd (%r10), %xmm3               /* A(i-1,j,k) */
    addsd %xmm3, %xmm0                /* t1 */

    /* j-direction term */
    lea  (%rax,%r13), %r10
    movsd (%r10), %xmm3               /* A(i,j+1,k) */
    subsd %xmm2, %xmm3                /* - 2C */
    mov  %rax, %r10
    sub  %r13, %r10
    movsd (%r10), %xmm4               /* A(i,j-1,k) */
    addsd %xmm4, %xmm3                /* t2 */

    /* k-direction term */
    movsd 8(%rax), %xmm4              /* A(i,j,k+1) */
    subsd %xmm2, %xmm4                /* - 2C */
    movsd -8(%rax), %xmm5             /* A(i,j,k-1) */
    addsd %xmm5, %xmm4                /* t3 */

    /* result = 0.125*t1 + 0.125*t2 + 0.125*t3 + C */
    mulsd %xmm8, %xmm0
    mulsd %xmm8, %xmm3
    mulsd %xmm8, %xmm4
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)

    add  $8, %rax
    add  $8, %rsi
    dec  %rdi
    jnz  .Lk_loop

    /* rax = &src(i,j,n-1); more interior j rows? */
    cmp  %r8, %rax
    jae  .Lj_done
    add  $16, %rax                    /* skip boundary k=0 of next row */
    add  $16, %rsi
    jmp  .Lj_loop

.Lj_done:
    /* advance to &src(i+1,1,1): skip rows j=n-1 and j=0 of next i */
    lea  (%rax,%r13,2), %rax
    add  $16, %rax
    lea  (%rsi,%r13,2), %rsi
    add  $16, %rsi
    cmp  %r9, %rax
    jb   .Li_loop
    ret

    .section .rodata
    .align 8
.LC0: .double 0.125
.LC1: .double 2.0

    .size heat3d, .-heat3d
