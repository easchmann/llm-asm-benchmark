/*
 * jacobi1d - 1D Jacobi stencil
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * The two inner loops of the reference are treated as independent
 * half-steps: each half-step reads from rdx (source) and writes to
 * rcx (destination), after which the pointers are swapped.  With
 * 2*tsteps half-steps (an even number) the pointers end up back at
 * A and B again.  Elements 0 and n-1 of both arrays are never
 * written.
 *
 * Register use (all caller-saved, nothing saved on the stack):
 *   rdi  remaining half-steps (2*tsteps)
 *   rsi  n
 *   rdx  source pointer
 *   rcx  destination pointer
 *   rax  index i
 *   r8   end of the vector part: 1 + ((n-2) & -4)
 *   r9   end of the interior:    n - 1
 *   ymm2 four copies of 3.0
 *   ymm0/ymm1, xmm0/xmm1  temporaries
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    add     %rdi, %rdi                  /* half-steps: 2*tsteps (>= 2) */
    vbroadcastsd .LC3(%rip), %ymm2      /* ymm2 = {3.0, 3.0, 3.0, 3.0} */

    lea     -2(%rsi), %r8
    and     $-4, %r8
    add     $1, %r8                     /* r8 = 1 + ((n-2) & -4) */
    lea     -1(%rsi), %r9               /* r9 = n-1 */

.Lhalfstep:
    mov     $1, %rax                    /* i = 1 */

    /* vector part: 4 elements per iteration */
.Lvec:
    cmp     %r8, %rax
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0        /* src[i-1 .. i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0   /* += src[i .. i+3] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0  /* += src[i+1 .. i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0           /* /= 3.0 */
    vmovupd %ymm0, (%rcx,%rax,8)          /* dst[i .. i+3] */
    add     $4, %rax
    jmp     .Lvec

    /* scalar remainder (also handles small n entirely) */
.Lscalar:
    cmp     %r9, %rax
    jge     .Lnext
    vmovsd  -8(%rdx,%rax,8), %xmm0        /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   /* += src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  /* += src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0           /* /= 3.0 */
    vmovsd  %xmm0, (%rcx,%rax,8)          /* dst[i] */
    inc     %rax
    jmp     .Lscalar

.Lnext:
    xchg    %rdx, %rcx                  /* swap source and destination */
    dec     %rdi
    jnz     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
