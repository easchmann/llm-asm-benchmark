    .file   "jacobi2d.S"
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12

    /* rdi = tsteps, rsi = n, rdx = A, rdx/rcx are the row-major bases */
    leaq    (%rdi,%rdi), %rdi           /* rdi = 2 * tsteps half-steps     */
    vbroadcastsd .LC0(%rip), %ymm15     /* ymm15 = 0.2 in all four lanes   */

    testq   %rdi, %rdi                  /* robustness for tsteps == 0      */
    jz      .Ldone

    .p2align 4
.Lhalf:
    /* source base = rdx, destination base = rcx; they are swapped below. */
    movq    %rdx, %rbx                  /* rbx = source row i-1            */
    leaq    (%rdx,%rsi,8), %r10         /* r10 = source row i              */
    leaq    (%r10,%rsi,8), %r12         /* r12 = source row i+1            */
    leaq    (%rcx,%rsi,8), %r11         /* r11 = destination row i         */

    leaq    -2(%rsi), %rax              /* n - 2                           */
    andq    $-4, %rax                   /* (n-2) & -4                      */
    incq    %rax                        /* rax = 1 + ((n-2) & -4)          */

    movq    $2, %r8                     /* r8 = i+1 ; first row is i = 1   */

    .p2align 4
.Lrow:
    movq    $1, %r9                     /* j = 1                           */
    cmpq    %rax, %r9                   /* any vector work at all?         */
    jae     .Lscalar_init

    .p2align 4
.Lvec:
    /* four columns j..j+3; left uses j-1, right uses j+1 (with lane j+4) */
    vmovupd (%r10,%r9,8), %ymm0         /* centre  A[i][j..j+3]            */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0/* + left   A[i][j-1..j+2]         */
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0 /* + right  A[i][j+1..j+4]         */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0  /* + row i+1                       */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0  /* + row i-1                       */
    vmulpd  %ymm15, %ymm0, %ymm0        /* * 0.2                           */
    vmovupd %ymm0, (%r11,%r9,8)         /* store B[i][j..j+3]              */
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lvec

.Lscalar_init:
    /* scalar columns j = rax .. n-2.  r9 is switched to k = j+1 so that
       "j < n-1" becomes "k < n", which can be tested against rsi directly. */
    incq    %r9                         /* k = j+1, column written is k-1  */
    cmpq    %rsi, %r9                   /* k < n ?                         */
    jae     .Lrow_end

    .p2align 4
.Lscalar:
    vmovsd  -8(%r10,%r9,8), %xmm0       /* centre  (column k-1)            */
    vaddsd  -16(%r10,%r9,8), %xmm0, %xmm0 /* + left  (column k-2)          */
    vaddsd  (%r10,%r9,8), %xmm0, %xmm0  /* + right (column k)              */
    vaddsd  -8(%r12,%r9,8), %xmm0, %xmm0/* + row i+1                       */
    vaddsd  -8(%rbx,%r9,8), %xmm0, %xmm0/* + row i-1                       */
    vmulsd  %xmm15, %xmm0, %xmm0        /* * 0.2                           */
    vmovsd  %xmm0, -8(%r11,%r9,8)       /* store B[i][k-1]                 */
    incq    %r9
    cmpq    %rsi, %r9
    jb      .Lscalar

.Lrow_end:
    /* advance all four row pointers by one row: 8 * n bytes               */
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    incq    %r8                         /* r8 = (i+1)+1 : next row's i+1   */
    cmpq    %rsi, %r8                   /* run while i+1 < n, i.e. i<n-1   */
    jb      .Lrow

    /* next half-step writes into the array it just read from              */
    xchgq   %rcx, %rdx
    decq    %rdi
    jnz     .Lhalf

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
