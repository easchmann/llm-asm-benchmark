.section .rodata
.align 8
.Lconst0_2:
    .quad 0x3FC999999999999A   /* 0.2 as IEEE-754 double */

.text
.globl jacobi2d
.type jacobi2d,@function

/*
 * JSTEP src, dst
 *   Computes, for all interior points (1<=i,j<=n-2):
 *     dst[i,j] = 0.2 * (src[i,j] + src[i,j-1] + src[i,j+1]
 *                        + src[i+1,j] + src[i-1,j])
 *
 * Expects:
 *   %r12 = row stride in bytes (n*8)
 *   %r13 = n-2  (loop count, both for i and j)
 *   %xmm1 = constant 0.2
 * Clobbers: %rax,%rbx,%rbp,%r8,%r9,%r10,%r14,%r15,%xmm0
 * Leaves %rdx,%rcx,%rsi,%rdi,%r12,%r13,%xmm1 unchanged.
 */
.macro JSTEP src, dst
    movq \src, %r14
    addq %r12, %r14          /* r14 = &src[1,0] */
    movq \dst, %r15
    addq %r12, %r15          /* r15 = &dst[1,0] */

    movq %r13, %r9            /* i-loop counter = n-2 */
1:
    leaq 8(%r14), %rax         /* pCur  = &src[i,1]   */
    movq %r14, %rbx
    subq %r12, %rbx
    addq $8, %rbx              /* pUp   = &src[i-1,1] */
    movq %r14, %rbp
    addq %r12, %rbp
    addq $8, %rbp              /* pDown = &src[i+1,1] */
    leaq 8(%r15), %r8          /* pDst  = &dst[i,1]   */

    movq %r13, %r10            /* j-loop counter = n-2 */
2:
    movsd   (%rax), %xmm0
    addsd -8(%rax), %xmm0
    addsd  8(%rax), %xmm0
    addsd   (%rbx), %xmm0
    addsd   (%rbp), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)

    addq $8, %rax
    addq $8, %rbx
    addq $8, %rbp
    addq $8, %r8
    decq %r10
    jnz 2b

    addq %r12, %r14
    addq %r12, %r15
    decq %r9
    jnz 1b
.endm

jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    testq %rdi, %rdi
    jle .Lepilogue

    leaq -2(%rsi), %r13        /* r13 = n-2 */
    testq %r13, %r13
    jle .Lepilogue

    movq %rsi, %r12
    shlq $3, %r12              /* r12 = n*8 (row stride in bytes) */

    movsd .Lconst0_2(%rip), %xmm1

.Lt_loop:
    /* rdx = A, rcx = B */
    JSTEP %rdx, %rcx            /* B = f(A) */
    JSTEP %rcx, %rdx            /* A = f(B) */

    decq %rdi
    jnz .Lt_loop

.Lepilogue:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size jacobi2d, .-jacobi2d
