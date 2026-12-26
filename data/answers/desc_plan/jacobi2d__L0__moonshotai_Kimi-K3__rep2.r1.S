/* jacobi2d.S
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax), AVX.
 *
 * Arguments:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step consists of TWO stencil passes:
 *   pass 1: B <- stencil(A)
 *   pass 2: A <- stencil(B)
 * We implement one generic pass (dst <- stencil(src)) and swap the two
 * base pointers after every pass, so the total number of passes executed
 * is 2*tsteps.
 *
 * Register usage inside the function:
 *   rbx = remaining passes = 2*tsteps (counts down)
 *   r12 = n
 *   r13 = src base (A on first pass, swapped with dst each pass)
 *   r14 = dst base (B on first pass)
 *   rbp = row stride in bytes = 8*n
 *   rsi = vecEnd  = 8*(n-5)   (last byte offset for a full 4-wide block)
 *   rdi = tailEnd = 8*(n-2)   (last interior column byte offset)
 *   r8  = &src[i][0]   (center row)
 *   r9  = &dst[i][0]
 *   r11 = &src[i+1][0] (down row)
 *   r15 = &src[i-1][0] (up row)
 *   r10 = remaining interior rows (counts down from n-2)
 *   rax = inner byte offset o = 8*j
 *   ymm7 = {0.2, 0.2, 0.2, 0.2}
 *   ymm0/xmm0 = accumulator
 */

    .globl  jacobi2d
    .type   jacobi2d, @function
    .text
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* rbx = tsteps                     */
    addq    %rbx, %rbx              /* rbx = 2*tsteps passes per step   */
    movq    %rsi, %r12              /* r12 = n                          */
    movq    %rdx, %r13              /* src = A                          */
    movq    %rcx, %r14              /* dst = B                          */

    leaq    0(,%rsi,8), %rbp        /* rbp = 8*n (row stride)           */
    leaq    -40(,%rsi,8), %rsi      /* rsi = vecEnd  = 8*(n-5)          */
    leaq    -16(,%r12,8), %rdi      /* rdi = tailEnd = 8*(n-2)          */

    vmovupd .LC0(%rip), %ymm7       /* broadcast constant 0.2           */

    testq   %rbx, %rbx
    jle     .Ldone                  /* tsteps <= 0: no-op               */

.Ltime:                             /* ---- one pass: dst <- stencil(src) ---- */
    leaq    (%r13,%rbp), %r8        /* r8  = &src[1][0]                 */
    leaq    (%r14,%rbp), %r9        /* r9  = &dst[1][0]                 */
    leaq    (%r13,%rbp,2), %r11     /* r11 = &src[2][0]                 */
    movq    %r13, %r15              /* r15 = &src[0][0]                 */
    leaq    -2(%r12), %r10          /* n-2 interior rows (>= 1)         */

.Lrow:                              /* ---- row i ---- */
    movl    $8, %eax                /* o = 8*j, start at j = 1          */

    cmpq    %rsi, %rax              /* vector loop: while o <= vecEnd   */
    jg      .Ltail_setup
.Lvec:
    vmovupd (%r8,%rax), %ymm0       /* center (i, j..j+3)               */
    vaddpd  -8(%r8,%rax), %ymm0, %ymm0   /* left (i, j-1)              */
    vaddpd  8(%r8,%rax), %ymm0, %ymm0    /* right (i, j+1)             */
    vaddpd  (%r11,%rax), %ymm0, %ymm0    /* down (i+1, j)              */
    vaddpd  (%r15,%rax), %ymm0, %ymm0    /* up   (i-1, j)              */
    vmulpd  %ymm7, %ymm0, %ymm0     /* * 0.2                            */
    vmovupd %ymm0, (%r9,%rax)
    addq    $32, %rax               /* j += 4                           */
    cmpq    %rsi, %rax
    jle     .Lvec

.Ltail_setup:
    cmpq    %rdi, %rax              /* scalar tail: while o <= tailEnd  */
    jg      .Lrowend
.Ltail:
    vmovsd  (%r8,%rax), %xmm0       /* center (i, j)                    */
    vaddsd  -8(%r8,%rax), %xmm0, %xmm0   /* left (i, j-1)              */
    vaddsd  8(%r8,%rax), %xmm0, %xmm0    /* right (i, j+1)             */
    vaddsd  (%r11,%rax), %xmm0, %xmm0    /* down (i+1, j)              */
    vaddsd  (%r15,%rax), %xmm0, %xmm0    /* up   (i-1, j)              */
    vmulsd  %xmm7, %xmm0, %xmm0     /* * 0.2                            */
    vmovsd  %xmm0, (%r9,%rax)
    addq    $8, %rax                /* j += 1                           */
    cmpq    %rdi, %rax
    jle     .Ltail

.Lrowend:
    addq    %rbp, %r8               /* advance all four row pointers    */
    addq    %rbp, %r9               /* by one row (8*n bytes)           */
    addq    %rbp, %r11
    addq    %rbp, %r15
    decq    %r10
    jne     .Lrow

    xchgq   %r13, %r14              /* swap src/dst for the next pass   */
    decq    %rbx
    jne     .Ltime

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 5
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2

    .section .note.GNU-stack,"",@progbits
