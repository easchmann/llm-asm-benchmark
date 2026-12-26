/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Each stencil point is computed as
 *    dst = 0.125 * (sum of the 6 neighbors) + 0.25 * center
 * which is algebraically identical to the reference expression.
 *
 * The inner k-loop is vectorized with AVX (4 doubles per vector) plus a
 * scalar tail.  r8/r9 are "walking" pointers: they always point at the
 * current (i,j,k) element of the source/destination array, so all six
 * neighbor accesses are single base+register or base+disp8 addresses.
 *
 * Register allocation:
 *   rax = i            rdx = j            rcx = k
 *   rbx = tsteps left  rbp = n            rsi = n-1     rdi = n-5
 *   r8  = src walker   r9  = dst walker
 *   r10 = A base       r11 = B base
 *   r12 =  n*n*8       r13 = -n*n*8       r14 = n*8     r15 = -n*8
 *   ymm14 = 0.125 (x4) ymm15 = 0.25 (x4)
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* One full stencil pass: dst(i,j,k) <- stencil(src) for all interior */
    .macro  PASS src dst
    lea     (\src,%r12), %r8        /* r8 = &src(1,1,1) */
    add     %r14, %r8
    add     $8, %r8
    lea     (\dst,%r12), %r9        /* r9 = &dst(1,1,1) */
    add     %r14, %r9
    add     $8, %r9
    mov     $1, %eax                /* i = 1 */
1:                                  /* i loop (do-while i < n-1) */
    mov     $1, %edx                /* j = 1 */
2:                                  /* j loop */
    mov     $1, %ecx                /* k = 1 */
3:                                  /* vector loop: while (k <= n-5) */
    cmp     %rdi, %rcx
    jg      4f
    vmovupd (%r8), %ymm0            /* center  */
    vmovupd (%r8,%r12), %ymm1       /* i+1     */
    vaddpd  (%r8,%r13), %ymm1, %ymm1/* + i-1   */
    vaddpd  (%r8,%r14), %ymm1, %ymm1/* + j+1   */
    vaddpd  (%r8,%r15), %ymm1, %ymm1/* + j-1   */
    vaddpd  8(%r8), %ymm1, %ymm1    /* + k+1   */
    vaddpd  -8(%r8), %ymm1, %ymm1   /* + k-1   */
    vmulpd  %ymm14, %ymm1, %ymm1    /* 0.125 * sum(neighbors) */
    vmulpd  %ymm15, %ymm0, %ymm0    /* 0.25  * center         */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add     $32, %r8
    add     $32, %r9
    add     $4, %rcx
    jmp     3b
4:                                  /* scalar tail: while (k < n-1) */
    cmp     %rsi, %rcx
    jge     5f
    vmovsd  (%r8), %xmm0
    vmovsd  (%r8,%r12), %xmm1
    vaddsd  (%r8,%r13), %xmm1, %xmm1
    vaddsd  (%r8,%r14), %xmm1, %xmm1
    vaddsd  (%r8,%r15), %xmm1, %xmm1
    vaddsd  8(%r8), %xmm1, %xmm1
    vaddsd  -8(%r8), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    add     $1, %rcx
    jmp     4b
5:                                  /* next j: (i,j,n-1) -> (i,j+1,1) = +2 elems */
    add     $16, %r8
    add     $16, %r9
    add     $1, %rdx
    cmp     %rsi, %rdx
    jl      2b
    /* next i: (i,n-2,n-1) -> (i+1,1,1) = +2n+2 elems = 2*nb + 16 bytes */
    lea     16(%r8,%r14,2), %r8
    lea     16(%r9,%r14,2), %r9
    add     $1, %rax
    cmp     %rsi, %rax
    jl      1b
    .endm

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* tsteps              */
    mov     %rsi, %rbp              /* n                   */
    mov     %rdx, %r10              /* A                   */
    mov     %rcx, %r11              /* B                   */
    lea     -1(%rbp), %rsi          /* n-1  (i/j/k bounds) */
    lea     -5(%rbp), %rdi          /* n-5  (vector bound) */
    mov     %rbp, %r12
    imul    %rbp, %r12
    shl     $3, %r12                /* n*n*8               */
    mov     %r12, %r13
    neg     %r13                    /* -(n*n*8)            */
    mov     %rbp, %r14
    shl     $3, %r14                /* n*8                 */
    mov     %r14, %r15
    neg     %r15                    /* -(n*8)              */

    vbroadcastsd .LC_eighth(%rip), %ymm14
    vbroadcastsd .LC_quarter(%rip), %ymm15

.Ltstep:                            /* tsteps >= 1 */
    PASS    %r10, %r11              /* B <- stencil(A) */
    PASS    %r11, %r10              /* A <- stencil(B) */
    dec     %rbx
    jnz     .Ltstep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC_eighth: .quad 0x3FC0000000000000    /* 0.125 */
.LC_quarter:.quad 0x3FD0000000000000    /* 0.25  */

    .section .note.GNU-stack,"",@progbits
