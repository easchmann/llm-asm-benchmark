.section .rodata
.align 8
.LC0:
    .double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    shl     $1, %rdi                  /* rdi = 2 * tsteps (half‑steps) */

    mov     %rsi, %r8                 /* r8 = n */
    sub     $2, %r8                   /* n‑2 */
    and     $-4, %r8                  /* (n‑2) & -4 */
    add     $1, %r8                   /* r8 = 1 + ((n‑2) & -4)  – end of vector part */

    mov     %rsi, %r9
    dec     %r9                       /* r9 = n‑1  – end of interior */

    vbroadcastsd .LC0(%rip), %ymm2    /* ymm2 = 3.0 in all four lanes */

.Lhalf_step:
    mov     $1, %rax                  /* i = 1 */

    /* Vectorized loop: process 4 doubles per iteration */
.Lvector:
    vmovupd -8(%rdx,%rax,8), %ymm0    /* src[i‑1 .. i+2] */
    vmovupd   0(%rdx,%rax,8), %ymm1   /* src[i   .. i+3] */
    vaddpd    %ymm1, %ymm0, %ymm0
    vmovupd   8(%rdx,%rax,8), %ymm1   /* src[i+1 .. i+4] */
    vaddpd    %ymm1, %ymm0, %ymm0
    vdivpd    %ymm2, %ymm0, %ymm0     /* divide by 3.0 */
    vmovupd   %ymm0, 0(%rcx,%rax,8)   /* dst[i .. i+3] */
    add       $4, %rax
    cmp       %r8, %rax
    jl        .Lvector

    /* Scalar loop: handle remainder (0‑3 elements) */
.Lscalar:
    vmovsd    -8(%rdx,%rax,8), %xmm0
    vaddsd    0(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd    8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd    .LC0(%rip), %xmm0, %xmm0
    vmovsd    %xmm0, 0(%rcx,%rax,8)
    inc       %rax
    cmp       %r9, %rax
    jl        .Lscalar

    /* Swap source and destination pointers */
    xchg      %rdx, %rcx
    dec       %rdi
    jnz       .Lhalf_step

    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
