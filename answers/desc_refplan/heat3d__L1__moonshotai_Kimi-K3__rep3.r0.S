/* heat3d: 7-point 3D heat stencil, tsteps timesteps.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B        (System V AMD64)
 *
 * Each timestep is two half-steps (A->B, then B->A), so the loop runs
 * 2*tsteps half-steps swapping src/dst each time.  Only interior points
 * 1 <= i,j,k <= n-2 are written; boundaries are never touched.
 *
 * Register use inside the loops:
 *   rsi = n, r15 = 8*n*n (i-plane stride, bytes)
 *   rdx = src, rcx = dst (swapped every half-step)
 *   r8  = i * 8*n*n      rdi = i count (n-2)  [2*tsteps saved on stack]
 *   rax = &src[i][j][0]  r9  = j count (n-2)
 *   rbx = line i-1, rbp = line i+1, r12 = line j-1, r13 = line j+1
 *   r14 = &dst[i][j][0]
 *   r10 = k, r11 = vector end 1+((n-2)&-4), then scalar bound n-1
 *   ymm15 = 0.125 broadcast, ymm0-ymm5 temporaries (xmm for scalar)
 */

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    add     %rdi, %rdi              /* 2*tsteps half-steps */
    mov     %rdi, (%rsp)

    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15                /* r15 = 8*n*n */

    vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 in all lanes */

.Lhalf:                             /* --- one half-step --- */
    mov     %r15, %r8               /* i offset for i = 1 */
    lea     -2(%rsi), %rdi          /* i count = n-2 */
.Li:
    lea     (%rdx,%r8), %rax
    lea     (%rax,%rsi,8), %rax     /* rax = &src[i][1][0] */
    lea     -2(%rsi), %r9           /* j count = n-2 */
.Lj:
    mov     %rax, %r14
    sub     %rdx, %r14
    add     %rcx, %r14              /* r14 = &dst[i][j][0] */
    mov     %rax, %rbx
    sub     %r15, %rbx              /* line i-1 */
    mov     %rax, %rbp
    add     %r15, %rbp              /* line i+1 */
    lea     (%rax,%rsi,8), %r13     /* line j+1 */
    lea     (,%rsi,8), %r10
    mov     %rax, %r12
    sub     %r10, %r12              /* line j-1 */

    lea     -2(%rsi), %r11          /* vector end = 1 + ((n-2) & -4) */
    and     $-4, %r11
    inc     %r11
    mov     $1, %r10                /* k = 1 */

.Lvec:                              /* vector part, 4 doubles per step */
    cmp     %r11, %r10
    jge     .Lscal0
    vmovupd (%rax,%r10,8), %ymm0    /* c */
    vaddpd  %ymm0, %ymm0, %ymm2     /* 2c */
    vmovupd (%rbp,%r10,8), %ymm1    /* i+1 */
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rbx,%r10,8), %ymm3    /* i-1 */
    vaddpd  %ymm3, %ymm1, %ymm1     /* d_i */
    vmovupd (%r13,%r10,8), %ymm3    /* j+1 */
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r12,%r10,8), %ymm4    /* j-1 */
    vaddpd  %ymm4, %ymm3, %ymm3     /* d_j */
    vmovupd 8(%rax,%r10,8), %ymm4   /* k+1 */
    vsubpd  %ymm2, %ymm4, %ymm4
    vmovupd -8(%rax,%r10,8), %ymm5  /* k-1 */
    vaddpd  %ymm5, %ymm4, %ymm4     /* d_k */
    vmulpd  %ymm15, %ymm1, %ymm1    /* c + .125*d_i + .125*d_j + .125*d_k */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)
    add     $4, %r10
    jmp     .Lvec

.Lscal0:
    lea     -1(%rsi), %r11          /* scalar bound = n-1 */
.Lscal:                             /* scalar remainder, same formula */
    cmp     %r11, %r10
    jge     .Lkdone
    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm2
    vmovsd  (%rbp,%r10,8), %xmm1
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rbx,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r12,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmovsd  -8(%rax,%r10,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)
    add     $1, %r10
    jmp     .Lscal

.Lkdone:
    lea     (%rax,%rsi,8), %rax     /* next j: advance line by 8*n */
    sub     $1, %r9
    jnz     .Lj
    add     %r15, %r8               /* next i */
    sub     $1, %rdi
    jnz     .Li

    xchg    %rdx, %rcx              /* swap src/dst for next half-step */
    subq    $1, (%rsp)
    jnz     .Lhalf

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125
