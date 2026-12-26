/* jacobi1d - 1D Jacobi stencil, 5-point-less: (x[i-1]+x[i]+x[i+1])/3
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
 * Requires AVX (vaddpd/vdivpd). Elements 0 and n-1 are never written.
 * The summation order matches the scalar C code: ((x[i-1]+x[i])+x[i+1])/3,
 * and a true division by 3 (not reciprocal multiplication) is used so the
 * rounding is exactly what a scalar "divide by 3.0" would produce.
 */

    .section .rodata
    .align 32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0

    .text
    .p2align 4
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    push %rbx

    /* Each timestep consists of two passes; alternate src/dst by swapping
       the pointers after each pass, so run 2*tsteps passes.               */
    lea    (%rdi,%rdi), %rbx        /* 2 * tsteps                        */
    mov    %rdx, %r10               /* r10 = src (starts as A)           */
    mov    %rcx, %r11               /* r11 = dst (starts as B)           */

.Ltimestep_loop:
    lea    -2(%rsi), %r9            /* r9 = count = n - 2 (elements 1..n-2) */
    mov    $1, %eax                 /* rax = i = 1                        */
    lea    -3(%r9), %r8             /* r8 = count - 3: last i for which a */
                                    /* full 4-lane vector fits (i+3<=count) */

    cmp    %r8, %rax
    jg     .Lscalar

    /* ---- vectorized main loop: 4 doubles per iteration ---- */
.Lvec_loop:
    vmovupd -8(%r10,%rax,8), %ymm1  /* src[i-1 .. i+2]                    */
    vmovupd  (%r10,%rax,8), %ymm0   /* src[i   .. i+3]                    */
    vmovupd  8(%r10,%rax,8), %ymm2  /* src[i+1 .. i+4]                    */
    vaddpd   %ymm1, %ymm0, %ymm0    /* lane: src[i-1] + src[i]            */
    vaddpd   %ymm2, %ymm0, %ymm0    /* lane: + src[i+1]                   */
    vdivpd   .Lthree(%rip), %ymm0, %ymm0  /* lane: / 3.0                 */
    vmovupd  %ymm0, (%r11,%rax,8)   /* dst[i .. i+3]                      */
    add      $4, %rax
    cmp      %r8, %rax
    jle      .Lvec_loop

    /* ---- scalar tail loop: 1..3 remaining elements ---- */
.Lscalar:
    cmp      %r9, %rax
    jg       .Lpass_done
.Lscalar_loop:
    vmovsd   -8(%r10,%rax,8), %xmm1 /* src[i-1]                           */
    vmovsd    (%r10,%rax,8), %xmm0  /* src[i]                             */
    vmovsd    8(%r10,%rax,8), %xmm2 /* src[i+1]                           */
    vaddsd   %xmm1, %xmm0, %xmm0    /* src[i-1] + src[i]                  */
    vaddsd   %xmm2, %xmm0, %xmm0    /* + src[i+1]                         */
    vdivsd   .Lthree(%rip), %xmm0, %xmm0  /* / 3.0                       */
    vmovsd   %xmm0, (%r11,%rax,8)   /* dst[i]                             */
    add      $1, %rax
    cmp      %r9, %rax
    jle      .Lscalar_loop

.Lpass_done:
    xchg    %r10, %r11              /* swap src/dst for the second pass
                                       (after an even number of passes the
                                       original assignment is restored)   */
    dec     %rbx
    jnz     .Ltimestep_loop

    vzeroupper
    pop     %rbx
    ret
    .size jacobi1d, .-jacobi1d
