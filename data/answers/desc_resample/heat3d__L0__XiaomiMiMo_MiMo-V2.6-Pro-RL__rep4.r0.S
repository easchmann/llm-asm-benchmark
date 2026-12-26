/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI :  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A and B are n x n x n arrays, element (i,j,k) is at ((i*n + j)*n + k),
 * i.e. the k index is contiguous.  Per time step the interior is updated
 * twice:  B = f(A) and then A = f(B), where f is the 7 point stencil.
 *
 * Implementation notes
 *  - the contiguous k dimension is processed with AVX registers holding
 *    4 doubles; (n-2) % 4 elements are handled with scalar instructions.
 *  - the stencil is evaluated in exactly the order of the C reference:
 *        ((j term + k term) * 0.125) + c   (see VROW below), where 0.125
 *    is a power of two and therefore the multiplications are exact.
 *  - only interior points are stored, boundaries are left untouched.
 *
 * register usage inside the sweeps
 *   r8  source base, r9  destination base (swapped per sweep)
 *   rbp  row  stride (n*8)            r12 plane stride (n*n*8)
 *   r13  n-2                          r15 time step counter
 *   rbx  j counter                    (%rsp) i counter
 *   rdi  src row (i,j,0)              r10  dst row (i,j,0)
 *   rsi  src row (i,j+1,0)            rax  src row (i,j-1,0)
 *   rcx  src row (i+1,j,0)            rdx  src row (i-1,j,0)
 *   r11  byte offset of the current k chunk   r14 loop counter
 */

        .text

/* ------------------------------------------------------------------ *
 *  4 wide (AVX) stencil step
 * ------------------------------------------------------------------ */
        .macro VROW
        vmovupd  %ymm0, 8(%rdi,%r11)          /* placeholder, see below */
        .endm

        .macro VSTENCIL
        vmovupd  8(%rdi,%r11), %ymm0          /* c = src[i,j,k]         */
        vaddpd   %ymm0, %ymm0, %ymm7          /* 2c                     */
        vmovupd  16(%rdi,%r11), %ymm1         /* src[i,j,k+1]           */
        vsubpd   %ymm7, %ymm1, %ymm1
        vaddpd   (%rdi,%r11), %ymm1, %ymm1    /* + src[i,j,k-1]         */
        vmovupd  8(%rsi,%r11), %ymm2          /* src[i,j+1,k]           */
        vsubpd   %ymm7, %ymm2, %ymm2
        vaddpd   8(%rax,%r11), %ymm2, %ymm2   /* + src[i,j-1,k]         */
        vmovupd  8(%rcx,%r11), %ymm3          /* src[i+1,j,k]           */
        vsubpd   %ymm7, %ymm3, %ymm3
        vaddpd   8(%rdx,%r11), %ymm3, %ymm3   /* + src[i-1,j,k]         */
        vaddpd   %ymm2, %ymm3, %ymm3          /* (i) + (j)              */
        vaddpd   %ymm1, %ymm3, %ymm3          /*        + (k)           */
        vmulpd   %ymm6, %ymm3, %ymm3          /* * 0.125                */
        vaddpd   %ymm0, %ymm3, %ymm3          /* + c                    */
        vmovupd  %ymm3, 8(%r10,%r11)          /* dst[i,j,k]             */
        .endm

/* ------------------------------------------------------------------ *
 *  scalar stencil step (tail of the k loop)
 * ------------------------------------------------------------------ */
        .macro SSTENCIL
        vmovsd   8(%rdi,%r11), %xmm0
        vaddsd   %xmm0, %xmm0, %xmm7
        vmovsd   16(%rdi,%r11), %xmm1
        vsubsd   %xmm7, %xmm1, %xmm1
        vaddsd   (%rdi,%r11), %xmm1, %xmm1
        vmovsd   8(%rsi,%r11), %xmm2
        vsubsd   %xmm7, %xmm2, %xmm2
        vaddsd   8(%rax,%r11), %xmm2, %xmm2
        vmovsd   8(%rcx,%r11), %xmm3
        vsubsd   %xmm7, %xmm3, %xmm3
        vaddsd   8(%rdx,%r11), %xmm3, %xmm3
        vaddsd   %xmm2, %xmm3, %xmm3
        vaddsd   %xmm1, %xmm3, %xmm3
        vmulsd   %xmm6, %xmm3, %xmm3
        vaddsd   %xmm0, %xmm3, %xmm3
        vmovsd   %xmm3, 8(%r10,%r11)
        .endm

/* ------------------------------------------------------------------ *
 *  one complete sweep: dst = f(src)   (r8 = src, r9 = dst)
 * ------------------------------------------------------------------ */
        .macro SWEEP
        movq    %r13, (%rsp)                  /* i counter = n-2        */
        leaq    (%r8,%r12), %rdi              /* src (1,0,0)            */
        addq    %rbp, %rdi                    /* src (1,1,0)            */
        leaq    (%r9,%r12), %r10              /* dst (1,0,0)            */
        addq    %rbp, %r10                    /* dst (1,1,0)            */

1:      /* -------- i loop : rdi = src row (i,1), r10 = dst row (i,1) -- */
        movq    %r13, %rbx                    /* j counter = n-2        */

2:      /* -------- j loop : rdi/r10 = rows (i,j) --------------------- */
        leaq    (%rdi,%rbp), %rsi             /* (i, j+1)               */
        movq    %rdi, %rax
        subq    %rbp, %rax                    /* (i, j-1)               */
        leaq    (%rdi,%r12), %rcx             /* (i+1, j)               */
        movq    %rdi, %rdx
        subq    %r12, %rdx                    /* (i-1, j)               */
        xorq    %r11, %r11                    /* k offset in bytes      */

        /* 8 elements per turn */
        movq    %r13, %r14
        shrq    $3, %r14
        jz      7f
3:
        VSTENCIL
        addq    $32, %r11
        VSTENCIL
        addq    $32, %r11
        decq    %r14
        jnz     3b
7:
        /* a leftover vector of 4 ? */
        testq   $4, %r13
        jz      6f
        VSTENCIL
        addq    $32, %r11
6:
        /* scalar tail: (n-2) % 4 elements */
        movq    %r13, %r14
        andq    $3, %r14
        jz      9f
5:
        SSTENCIL
        addq    $8, %r11
        decq    %r14
        jnz     5b
9:
        addq    %rbp, %rdi                    /* next j                 */
        addq    %rbp, %r10
        decq    %rbx
        jnz     2b

        leaq    (%rdi,%rbp,2), %rdi           /* (i+1, 1)               */
        leaq    (%r10,%rbp,2), %r10
        decq    (%rsp)                        /* next i                 */
        jnz     1b
        .endm

/* ------------------------------------------------------------------ */
        .globl  heat3d
        .type   heat3d,@function
        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                      /* i counter scratch      */

        movq    %rdi, %r15                    /* tsteps                 */
        leaq    -2(%rsi), %r13                /* n-2                    */
        leaq    (,%rsi,8), %rbp               /* row stride   8*n       */
        movq    %rbp, %r12
        imulq   %rsi, %r12                    /* plane stride 8*n*n     */
        movq    %rdx, %r8                     /* A                      */
        movq    %rcx, %r9                     /* B                      */

        vmovupd .LC0(%rip), %ymm6             /* 0.125 in every lane    */

        testq   %r15, %r15
        jle     .Ldone

.Ltloop:
        SWEEP                                 /* B = f(A)               */
        xchgq   %r8, %r9
        SWEEP                                 /* A = f(B)               */
        xchgq   %r8, %r9
        decq    %r15
        jnz     .Ltloop

.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.LC0:
        .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125
