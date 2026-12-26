/* heat3d.s — GNU assembler, AT&T syntax, x86-64 System V
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each timestep performs two stencil sweeps:
 *   pass 0: B[i][j][k] = A[i][j][k] + 0.125 * ( laplacian of A )
 *   pass 1: A[i][j][k] = B[i][j][k] + 0.125 * ( laplacian of B )
 *
 * The k axis is contiguous, so it is vectorized 4 doubles at a time with
 * AVX (unaligned loads/stores), with an AVX scalar tail.  Registers:
 *   r9  = 8*n      (j stride, bytes)
 *   r10 = 8*n*n    (i stride, bytes)
 *   r8  = -8*n*n   (used as index for -i neighbour)
 *   r11 = -8*n     (used as index for -j neighbour)
 */

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14

    mov    %rdi, %r12              /* remaining timesteps                */
    mov    %rsi, %r13              /* n                                  */
    mov    %rdx, %rbx              /* A                                  */
    mov    %rcx, %rbp              /* B                                  */

    vmovddup .Lc125(%rip), %ymm15 /* 0.125 in all lanes of ymm15        */

    /* byte strides (constant for the whole call) */
    mov    %r13, %r9
    shl    $3, %r9                 /* r9  = 8*n                          */
    mov    %r13, %r10
    imul   %r9, %r10               /* r10 = n * 8n = 8*n*n               */
    mov    %r10, %r8
    neg    %r8                     /* r8  = -8*n*n                       */
    mov    %r9, %r11
    neg    %r11                    /* r11 = -8*n                         */

.Ltime_loop:
    xor    %r14d, %r14d            /* pass = 0                           */
.Lpass_loop:
    mov    %rbx, %rdi              /* default: src = A, dst = B          */
    mov    %rbp, %rsi
    test   %r14, %r14
    jz     .Lhave_ptr
    xchg   %rdi, %rsi              /* pass 1: src = B, dst = A           */
.Lhave_ptr:
    add    %r10, %rdi
    add    %r9, %rdi
    add    $8, %rdi                /* rdi -> src centre element (1,1,1)  */
    add    %r10, %rsi
    add    %r9, %rsi
    add    $8, %rsi                /* rsi -> dst centre element (1,1,1)  */

    mov    %r13, %rax
    sub    $2, %rax                /* number of interior i rows          */
.Li_loop:
    mov    %r13, %rdx
    sub    $2, %rdx                /* number of interior j rows          */
.Lj_loop:
    mov    %r13, %rcx
    sub    $2, %rcx                /* interior k count (n-2)             */
    shr    $2, %rcx                /* vector iterations = (n-2)/4        */
    jz     .Lk_tail
.Lk_vec:
    vmovupd (%rdi), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm5     /* 2*c                                */
    vmovupd 8(%rdi), %ymm1
    vsubpd  %ymm5, %ymm1, %ymm1     /* +k  - 2c                           */
    vmovupd -8(%rdi), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     /* +k  - 2c + -k                      */
    vmovupd (%rdi,%r9), %ymm2
    vsubpd  %ymm5, %ymm2, %ymm2     /* +j  - 2c                           */
    vmovupd (%rdi,%r11), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2     /* +j  - 2c + -j                      */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdi,%r10), %ymm2
    vsubpd  %ymm5, %ymm2, %ymm2     /* +i  - 2c                           */
    vmovupd (%rdi,%r8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2     /* +i  - 2c + -i                      */
    vaddpd  %ymm2, %ymm1, %ymm1     /* full second-difference sum         */
    vmulpd  %ymm15, %ymm1, %ymm1    /* * 0.125                            */
    vaddpd  %ymm0, %ymm1, %ymm1     /* + c                                */
    vmovupd %ymm1, (%rsi)
    add    $32, %rdi
    add    $32, %rsi
    dec    %rcx
    jnz    .Lk_vec

.Lk_tail:
    mov    %r13, %rcx
    sub    $2, %rcx
    and    $3, %rcx                /* (n-2) % 4 scalar elements          */
    jz     .Lk_done
.Lk_scalar:
    vmovsd (%rdi), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm5     /* 2*c                                */
    vmovsd 8(%rdi), %xmm1
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  -8(%rdi), %xmm1, %xmm1
    vmovsd (%rdi,%r9), %xmm2
    vsubsd  %xmm5, %xmm2, %xmm2
    vaddsd  (%rdi,%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd (%rdi,%r10), %xmm2
    vsubsd  %xmm5, %xmm2, %xmm2
    vaddsd  (%rdi,%r8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %rcx
    jnz    .Lk_scalar
.Lk_done:
    /* pointer now at (i, j, n-1); advance to (i, j+1, 1): +2 elements */
    add    $16, %rdi
    add    $16, %rsi
    dec    %rdx
    jnz    .Lj_loop

    /* pointer now at (i, n-1, 1); advance to (i+1, 1, 1): +2n elements */
    add    %r9, %rdi
    add    %r9, %rdi
    add    %r9, %rsi
    add    %r9, %rsi
    dec    %rax
    jnz    .Li_loop

    inc    %r14
    cmp    $2, %r14
    jb     .Lpass_loop

    dec    %r12
    jnz    .Ltime_loop

    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.Lc125:
    .quad 0x3fc0000000000000        /* 0.125 */
