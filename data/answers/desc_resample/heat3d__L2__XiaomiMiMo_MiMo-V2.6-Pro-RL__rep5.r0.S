/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * One time step consists of two half-steps:
 *     B(i,j,k) = A(i,j,k) + 0.125 * ( D_i + D_j + D_k )   (A -> B)
 *     A(i,j,k) = B(i,j,k) + 0.125 * ( D_i + D_j + D_k )   (B -> A)
 * with D_i = A(i+1,j,k) - 2*A(i,j,k) + A(i-1,j,k), etc., for
 * 1 <= i,j,k <= n-2.  Element (i,j,k) lives at ((i*n+j)*n + k).
 *
 * The k direction is contiguous, so the k loop is vectorised with
 * 4 doubles per iteration (AVX, 256-bit); the remaining 0..3 k values
 * are done scalar.  All loads/stores are unaligned.
 *
 * Because the k loop walks each row from k=1 up to k=n-2, its pointers
 * end up exactly at the k=1 slot of the row's successor:
 *     row (i,j) -> row(i,j+1)   : +16 bytes
 *     row (i,n-1) -> row(i+1,1) : +16*n = 2*(8*n) bytes
 *
 * Register use in the loops:
 *   rax  = A (source base of current half-step)
 *   rbx  = B (dest   base of current half-step)
 *   r12  = number of half-steps left (2*tsteps)
 *   r13  = -8*n*n (i-1),  r14 = +8*n*n (i+1)
 *   r15  = -8*n   (j-1),  rsi = +8*n   (j+1)
 *   r11  = n-2, r9 = (n-2)>>2, r10 = (n-2)&3
 *   rbp  = i loop counter, rdi = j loop counter, r8 = k loop counter
 *   rcx  = current source k pointer, rdx = current destination k pointer
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d,@function

heat3d:
        testq   %rdi,%rdi
        jle     .Lexit
        cmpq    $3,%rsi
        jl      .Lexit

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi,%r11                       /* n                        */
        movq    %rdx,%rax                       /* A                        */
        movq    %rcx,%rbx                       /* B                        */
        leaq    (%rdi,%rdi),%r12                /* 2*tsteps half steps      */

        leaq    (,%rsi,8),%rsi                  /* rsi =  8*n   = +jstride  */
        movq    %rsi,%r15
        negq    %r15                            /* r15 = -8*n   = -jstride  */
        movq    %r11,%r14
        imulq   %rsi,%r14                       /* r14 = 8*n*n  = +istride  */
        movq    %r14,%r13
        negq    %r13                            /* r13 = -8*n*n = -istride  */

        leaq    -2(%r11),%r11                   /* r11 = n-2                */
        movq    %r11,%r9
        shrq    $2,%r9                          /* r9  = (n-2)>>2  blocks   */
        movq    %r11,%r10
        andq    $3,%r10                         /* r10 = (n-2)&3   tail     */

        /* ---- one half step: source = [rax], destination = [rbx] ---- */
.Lpass:
        leaq    8(%rax,%r14,1),%rcx             /* src(1,0,1)               */
        leaq    8(%rbx,%r14,1),%rdx             /* dst(1,0,1)               */
        addq    %rsi,%rcx                       /* src(1,1,1)               */
        addq    %rsi,%rdx                       /* dst(1,1,1)               */

        movq    %r11,%rbp                       /* i counter                */
.Li:
        movq    %r11,%rdi                       /* j counter                */
.Lj:
        movq    %r9,%r8                         /* k-vector-block counter   */
        testq   %r8,%r8
        jz      .Ltail

        /* ----- 4 consecutive k values (k .. k+3) ----- */
.Lvec:
        vmovupd -8(%rcx),%ymm0                  /* A(i,j,k-1 .. k+2)        */
        vmovupd  8(%rcx),%ymm1                  /* A(i,j,k+1 .. k+4)        */
        vmovupd (%rcx,%r15,1),%ymm2             /* A(i,j-1,k .. k+3)        */
        vmovupd (%rcx,%rsi,1),%ymm3             /* A(i,j+1,k .. k+3)        */
        vmovupd (%rcx,%r13,1),%ymm4             /* A(i-1,j,k .. k+3)        */
        vmovupd (%rcx,%r14,1),%ymm5             /* A(i+1,j,k .. k+3)        */
        vmovupd (%rcx),%ymm6                    /* A(i,j,k .. k+3)          */

        vaddpd  %ymm6,%ymm6,%ymm7               /* 2*center                 */
        vsubpd  %ymm7,%ymm5,%ymm8               /* A(i+1) - 2*center        */
        vaddpd  %ymm4,%ymm8,%ymm8               /* D_i                      */
        vsubpd  %ymm7,%ymm3,%ymm9
        vaddpd  %ymm2,%ymm9,%ymm9               /* D_j                      */
        vsubpd  %ymm7,%ymm1,%ymm10
        vaddpd  %ymm0,%ymm10,%ymm10             /* D_k                      */
        vaddpd  %ymm9,%ymm8,%ymm8               /* D_i + D_j                */
        vaddpd  %ymm10,%ymm8,%ymm8              /* D_i + D_j + D_k          */
        vmulpd  .LC0(%rip),%ymm8,%ymm8          /* 0.125 * (...)            */
        vaddpd  %ymm6,%ymm8,%ymm6               /* centre + 0.125*(...)     */
        vmovupd %ymm6,(%rdx)

        addq    $32,%rcx
        addq    $32,%rdx
        decq    %r8
        jnz     .Lvec

        /* ----- scalar tail: up to 3 remaining k values ----- */
.Ltail:
        movq    %r10,%r8
        testq   %r8,%r8
        jz      .Lrow
.Lscl:
        vmovsd  -8(%rcx),%xmm0                  /* centre-1                 */
        vmovsd   8(%rcx),%xmm1                  /* centre+1                 */
        vmovsd  (%rcx,%r15,1),%xmm2             /* j-1                      */
        vmovsd  (%rcx,%rsi,1),%xmm3             /* j+1                      */
        vmovsd  (%rcx,%r13,1),%xmm4             /* i-1                      */
        vmovsd  (%rcx,%r14,1),%xmm5             /* i+1                      */
        vmovsd  (%rcx),%xmm6                    /* centre                   */

        vaddsd  %xmm6,%xmm6,%xmm7               /* 2*centre                 */
        vsubsd  %xmm7,%xmm5,%xmm8
        vaddsd  %xmm4,%xmm8,%xmm8               /* D_i                      */
        vsubsd  %xmm7,%xmm3,%xmm9
        vaddsd  %xmm2,%xmm9,%xmm9               /* D_j                      */
        vsubsd  %xmm7,%xmm1,%xmm10
        vaddsd  %xmm0,%xmm10,%xmm10             /* D_k                      */
        vaddsd  %xmm9,%xmm8,%xmm8
        vaddsd  %xmm10,%xmm8,%xmm8              /* D_i + D_j + D_k          */
        vmulsd  .LC1(%rip),%xmm8,%xmm8          /* 0.125 * (...)            */
        vaddsd  %xmm6,%xmm8,%xmm6               /* centre + 0.125*(...)     */
        vmovsd  %xmm6,(%rdx)

        addq    $8,%rcx
        addq    $8,%rdx
        decq    %r8
        jnz     .Lscl

        /* ----- next j row (pointers already sit at k=n-1) ----- */
.Lrow:
        addq    $16,%rcx                        /* -> k=1 of next j row     */
        addq    $16,%rdx
        decq    %rdi
        jnz     .Lj

        /* ----- next i row, j=1, k=1 ----- */
        leaq    (%rcx,%rsi,2),%rcx              /* +16*n = 2*(8*n)          */
        leaq    (%rdx,%rsi,2),%rdx
        decq    %rbp
        jnz     .Li

        /* ---- swap roles of A and B for the next half step ---- */
        xchgq   %rax,%rbx
        decq    %r12
        jnz     .Lpass

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Lexit:
        ret
        .size   heat3d,.-heat3d

        .section .rodata
        .align 32
.LC0:
        .double 0.125,0.125,0.125,0.125
        .align 8
.LC1:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
