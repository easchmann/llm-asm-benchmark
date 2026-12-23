/* jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V x86-64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each of the 2*tsteps half-steps computes, for 1 <= i <= n-2:
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 * with src/dst alternating between A and B (B is updated first).
 * AVX (4 doubles/vector) main loop plus a scalar epilogue.
 * The divide (not a reciprocal multiply) and the summation order
 * match the C expression exactly, so results are bit-identical
 * to (A[i-1] + A[i] + A[i+1]) / 3.0.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    vbroadcastsd .LC3(%rip), %ymm4     /* ymm4 = { 3.0, 3.0, 3.0, 3.0 } */
    lea     (%rdi,%rdi), %r8           /* r8  = 2*tsteps half-steps      */
    lea     -5(%rsi), %r10             /* r10 = largest i with i+3<=n-2  */
    lea     -2(%rsi), %r11             /* r11 = last interior index n-2  */
    /* src = rdx, dst = rcx */

    .p2align 4
.Lhalfstep:
    mov     $1, %eax                   /* i = 1                        */
    cmp     %r10, %rax
    jg      .Lscalar                   /* too few elements for vectors */

    .p2align 4
.Lvector:                              /* 4 elements per iteration     */
    vmovupd -8(%rdx,%rax,8), %ymm0     /* src[i-1] .. src[i+2]         */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0    /* += src[i] .. src[i+3]    */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0   /* += src[i+1] .. src[i+4]  */
    vdivpd  %ymm4, %ymm0, %ymm0        /* / 3.0                        */
    vmovupd %ymm0, (%rcx,%rax,8)       /* dst[i] .. dst[i+3]           */
    add     $4, %rax
    cmp     %r10, %rax
    jle     .Lvector

    .p2align 4
.Lscalar:                              /* remaining interior elements  */
    cmp     %r11, %rax
    jg      .Lnext
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    add     $1, %rax
    jmp     .Lscalar

.Lnext:
    xchg    %rdx, %rcx                 /* swap src and dst             */
    sub     $1, %r8
    jne     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
