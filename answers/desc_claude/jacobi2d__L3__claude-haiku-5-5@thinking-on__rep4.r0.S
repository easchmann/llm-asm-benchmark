/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * Each sweep reads one array and writes the interior of the other.
 * The loop runs 2*tsteps sweeps and swaps src/dst after each one,
 * so the sequence is A->B, B->A, ... and the final result is in A.
 * Within a sweep the sum is accumulated in the same order as the
 * scalar reference, so results match it bit for bit.
 * Interior elements are processed 4 at a time with AVX (vmovupd and
 * friends, which need no alignment), with a scalar tail for the rest.
 * Only r8-r15, rax, rdx, rsi, rdi, rcx and ymm0/ymm15 are used.
 * Only r12-r15 are callee-saved, and they are the only ones pushed.
 */

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Ldone

    movq %rsi, %r8                 /* r8  = n                         */
    leaq (,%rsi,8), %r9            /* r9  = row stride in bytes (n*8) */
    movq %r9, %r15
    negq %r15                      /* r15 = -row stride               */
    leaq (%rdi,%rdi), %r11         /* r11 = number of sweeps = 2*tsteps */
    leaq -2(%r8), %r10             /* r10 = number of interior rows   */

    movq %rdx, %rax                /* rax = src base (A)              */
    movq %rcx, %rdx                /* rdx = dst base (B)              */

    vbroadcastsd .LC0(%rip), %ymm15

.Lpass:
    /* r13 = &src[1][1], r14 = &dst[1][1] */
    movq %rax, %r13
    addq %r9, %r13
    addq $8, %r13
    movq %rdx, %r14
    addq %r9, %r14
    addq $8, %r14

    movq %r10, %r12                /* rows remaining                  */

.Lrow:
    movq %r13, %rsi                /* rsi -> src element (i, 1)       */
    movq %r14, %rdi                /* rdi -> dst element (i, 1)       */
    leaq -2(%r8), %rcx             /* columns remaining = n-2         */

.Lvec:
    cmpq $4, %rcx
    jl .Ltail
    vmovupd (%rsi), %ymm0                  /* A[i][j]           */
    vaddpd -8(%rsi), %ymm0, %ymm0          /* + A[i][j-1]       */
    vaddpd 8(%rsi), %ymm0, %ymm0           /* + A[i][j+1]       */
    vaddpd (%rsi,%r9), %ymm0, %ymm0        /* + A[i+1][j]       */
    vaddpd (%rsi,%r15), %ymm0, %ymm0       /* + A[i-1][j]       */
    vmulpd %ymm15, %ymm0, %ymm0            /* * 0.2             */
    vmovupd %ymm0, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    subq $4, %rcx
    jmp .Lvec

.Ltail:
    testq %rcx, %rcx
    jle .Lrowend
.Lscalar:
    vmovsd (%rsi), %xmm0
    vaddsd -8(%rsi), %xmm0, %xmm0
    vaddsd 8(%rsi), %xmm0, %xmm0
    vaddsd (%rsi,%r9), %xmm0, %xmm0
    vaddsd (%rsi,%r15), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lscalar

.Lrowend:
    addq %r9, %r13
    addq %r9, %r14
    decq %r12
    jnz .Lrow

    /* swap src and dst for the next sweep */
    xchgq %rax, %rdx
    decq %r11
    jnz .Lpass

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
