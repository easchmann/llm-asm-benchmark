/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each timestep does two sweeps: B <- stencil(A), then A <- stencil(B).
 * Each interior element is computed as 0.2 * (c + l + r + d + u), summed
 * left to right, so the vector and scalar paths give bit-identical results.
 * The vector path uses AVX (4 doubles per iteration); a scalar loop handles
 * the remainder. No AVX-512 and no external calls.
 */

    .section .rodata
    .align 8
.LC_0_2:
    .double 0.2

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    test %rdi, %rdi            /* tsteps <= 0 : nothing to do */
    jle  .Lexit
    cmp  $3, %rsi              /* n < 3 : no interior */
    jl   .Lexit

    /* Loop-invariant values */
    mov  %rdi, %r8             /* r8  = timesteps remaining */
    mov  %rsi, %r12
    shl  $3, %r12              /* r12 = row stride in bytes = n*8 */
    lea  -2(%rsi), %r13        /* r13 = last interior row/col index n-2 */
    lea  -1(%rsi), %r14        /* r14 = scalar j bound (j < n-1) */
    lea  -4(%rsi), %r9         /* r9  = vector j bound (j < n-4) */
    mov  %rdx, %r10            /* r10 = current source matrix */
    mov  %rcx, %r11            /* r11 = current destination matrix */

    vbroadcastsd .LC_0_2(%rip), %ymm15   /* ymm15 = {0.2, 0.2, 0.2, 0.2} */

.Ltstep:
    mov  $2, %r15              /* two sweeps per timestep */

.Lsweep:
    mov  $1, %rbp              /* i = 1 */

.Lrow:
    mov  %rbp, %rax
    imul %r12, %rax            /* rax = i * stride */
    lea  (%r10, %rax), %rbx    /* rbx = &src[i][0] */
    mov  %rbx, %rsi
    sub  %r12, %rsi            /* rsi = &src[i-1][0] */
    lea  (%rbx, %r12), %rdx    /* rdx = &src[i+1][0] */
    lea  (%r11, %rax), %rdi    /* rdi = &dst[i][0] */

    mov  $1, %rax              /* j = 1 */

    /* Vector loop: process j, j+1, j+2, j+3 while j < n-4 */
    cmp  %r9, %rax
    jge  .Lvec_done
.Lvec:
    vmovupd      (%rbx, %rax, 8), %ymm0          /* center */
    vaddpd    -8(%rbx, %rax, 8), %ymm0, %ymm0    /* + left  */
    vaddpd     8(%rbx, %rax, 8), %ymm0, %ymm0    /* + right */
    vaddpd       (%rdx, %rax, 8), %ymm0, %ymm0    /* + down  */
    vaddpd       (%rsi, %rax, 8), %ymm0, %ymm0    /* + up    */
    vmulpd    %ymm15, %ymm0, %ymm0
    vmovupd   %ymm0, (%rdi, %rax, 8)
    add  $4, %rax
    cmp  %r9, %rax
    jl   .Lvec
.Lvec_done:

    /* Scalar tail: remaining j while j < n-1 */
    cmp  %r14, %rax
    jge  .Lscalar_done
.Lscalar:
    vmovsd       (%rbx, %rax, 8), %xmm0
    vaddsd    -8(%rbx, %rax, 8), %xmm0, %xmm0
    vaddsd     8(%rbx, %rax, 8), %xmm0, %xmm0
    vaddsd       (%rdx, %rax, 8), %xmm0, %xmm0
    vaddsd       (%rsi, %rax, 8), %xmm0, %xmm0
    vmulsd    %xmm15, %xmm0, %xmm0
    vmovsd    %xmm0, (%rdi, %rax, 8)
    inc  %rax
    cmp  %r14, %rax
    jl   .Lscalar
.Lscalar_done:

    inc  %rbp
    cmp  %r13, %rbp
    jle  .Lrow

    /* Swap roles: next sweep reads what was just written */
    xchg %r10, %r11
    dec  %r15
    jnz  .Lsweep

    dec  %r8
    jnz  .Ltstep

.Lexit:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
