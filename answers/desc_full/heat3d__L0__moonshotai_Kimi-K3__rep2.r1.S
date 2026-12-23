/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Per point, evaluated in the same order as the C reference:
 *   t1 = 0.125 * ((i+1) - 2*c + (i-1))
 *   t2 = 0.125 * ((j+1) - 2*c + (j-1))
 *   t3 = 0.125 * ((k+1) - 2*c + (k-1))
 *   dst = (t1 + t2 + t3) + c
 * (multiplications by 2.0 and 0.125 are exact, so this is
 *  bit-identical to the scalar C loop evaluated left to right)
 *
 * The k-loop is vectorized with AVX (4 doubles/vector) + scalar tail.
 * r8/r9 are walking pointers that always denote the current (i,j,k)
 * element of src/dst, so the six neighbors use base+register or
 * base+disp8 addressing.
 *
 * Register allocation:
 *   rax = i            rdx = j            rcx = k
 *   rbx = tsteps left  rbp = n            rsi = n-1    rdi = n-5
 *   r8  = src walker   r9  = dst walker
 *   r10 = A base       r11 = B base
 *   r12 =  n*n*8       r13 = -n*n*8       r14 = n*8    r15 = -n*8
 *   ymm14 = 0.125 (x4)
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* One full stencil pass: dst(i,j,k) <- stencil(src) for all interior */
    .macro  PASS src dst
    lea     (\src,%r12), %r8
    add     %r14, %r8
    add     $8, %r8                 /* r8 = &src(1,1,1) */
    lea     (\dst,%r12), %r9
    add     %r14, %r9
    add     $8, %r9                 /* r9 = &dst(1,1,1) */
    mov     $1, %eax                /* i = 1 */
1:                                  /* i loop (do-while i < n-1) */
    mov     $1, %edx                /* j = 1 */
2:                                  /* j loop */
    mov     $1, %ecx                /* k = 1 */
3:                                  /* vector loop: while (k <= n-5) */
    cmp     %rdi, %rcx
    jg      4f
    vmovupd (%r8), %ymm0            /* c   */
    vaddpd  %ymm0, %ymm0, %ymm1     /* 2*c */
    vmovupd (%r8,%r12), %ymm2       /* (i+1,j,k)        */
    vsubpd  %ymm1, %ymm2, %ymm2     /*  - 2c            */
    vaddpd  (%r8,%r13), %ymm2, %ymm2/*  + (i-1,j,k)     */
    vmulpd  %ymm14, %ymm2, %ymm2    /*  * 0.125         */
    vmovupd (%r8,%r14), %ymm3       /* (i,j+1,k)        */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r8,%r15), %ymm3, %ymm3/*  + (i,j-1,k)     */
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd 8(%r8), %ymm4           /* (i,j,k+1)        */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r8), %ymm4, %ymm4   /*  + (i,j,k-1)     */
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2     /* t1 + t2          */
    vaddpd  %ymm4, %ymm2, %ymm2     /*  + t3            */
    vaddpd  %ymm0, %ymm2, %ymm2     /*  + c             */
    vmovupd %ymm2, (%r9)
    add     $32, %r8
    add     $32, %r9
    add     $4, %rcx
    jmp     3b
4:                                  /* scalar tail: while (k < n-1) */
    cmp     %rsi, %rcx
    jge     5f
    vmovsd  (%r8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%r8,%r12), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%r13), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  (%r8,%r14), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r8,%r15), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  8(%r8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r8), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    add     $8, %r8
    add     $8, %r9
    add     $1, %rcx
    jmp     4b
5:
    /* next j: (i,j,n-1) -> (i,j+1,1) = +2 elements */
    add     $16, %r8
    add     $16, %r9
    add     $1, %rdx
    cmp     %rsi, %rdx
    jl      2b
    /* next i: (i,n-1,1) -> (i+1,1,1) = +2n elements = 2*(n*8) bytes */
    lea     (%r8,%r14,2), %r8
    lea     (%r9,%r14,2), %r9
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
    lea     -1(%rbp), %rsi          /* n-1  (i/j/k bound)  */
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

    .section .note.GNU-stack,"",@progbits
