/* heat3d: 3-D heat stencil, ping-pong between A and B.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * For each interior point (i,j,k), 1 <= i,j,k <= n-2:
 *   X[i,j,k] = 0.125*((Y[i+1]-2Y+Y[i-1]) + (Y[j+1]-2Y+Y[j-1]) + (Y[k+1]-2Y+Y[k-1])) + Y
 * with Y the source array and X the destination (summation order matches
 * the reference heat-3d kernel). Boundary elements are never written.
 *
 * Register use inside the kernel:
 *   r8  = src base, r9 = dst base (swapped after every half-step)
 *   r10 = n*8 (j stride in bytes), r11 = n*n*8 (i stride in bytes)
 *   r13 = i, r14 = j, r15 = remaining half-steps (2*tsteps)
 *   rcx = &src[i][j][n-2], rdx = &dst[i][j][n-2]
 *   rdi/rbp = i-1 / i+1 row pointers, rax/r12 = j-1 / j+1 row pointers
 *   rbx = k index relative to n-2 (runs from 1-(n-2) up to 0)
 * Stack locals: 0(%rsp) = n-2, 8(%rsp) = 8*(n-2).
 */

    .section .rodata
    .align 8
.LC0125:
    .double 0.125

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    test %rdi, %rdi
    jle  .Ldone

    mov  %rdx, %r8              /* src = A */
    mov  %rcx, %r9              /* dst = B */
    lea  (%rdi,%rdi), %r15      /* 2*tsteps half-steps */

    lea  -2(%rsi), %rax         /* L = n-2 */
    mov  %rax, (%rsp)
    shl  $3, %rax
    mov  %rax, 8(%rsp)          /* 8*(n-2) */

    mov  %rsi, %r10
    shl  $3, %r10               /* j stride = n*8 */
    mov  %rsi, %r11
    imul %rsi, %r11
    shl  $3, %r11               /* i stride = n*n*8 */

    vbroadcastsd .LC0125(%rip), %ymm8

.Lstep:
    mov  $1, %r13
.Li:
    mov  $1, %r14
.Lj:
    /* byte offset of element (i, j, n-2) */
    mov  %r13, %rax
    imul %r11, %rax             /* i*si */
    mov  %r14, %rdx
    imul %r10, %rdx             /* j*sj */
    add  %rdx, %rax
    add  8(%rsp), %rax          /* + 8*(n-2) */

    lea  (%r8,%rax), %rcx       /* src center */
    lea  (%r9,%rax), %rdx       /* dst center */
    lea  (%rcx,%r11), %rbp      /* src i+1 */
    mov  %rcx, %rdi
    sub  %r11, %rdi             /* src i-1 */
    lea  (%rcx,%r10), %r12      /* src j+1 */
    mov  %rcx, %rax
    sub  %r10, %rax             /* src j-1 */

    mov  $1, %rbx
    sub  (%rsp), %rbx           /* t = 1 - (n-2) */

    /* vector loop: 4 k-points per iteration while t+3 <= 0 */
.Lvec:
    cmp  $-3, %rbx
    jg   .Ltail

    vmovupd (%rcx,%rbx,8), %ymm0        /* a */
    vaddpd  %ymm0, %ymm0, %ymm1         /* 2a */

    vmovupd (%rbp,%rbx,8), %ymm3        /* i+1 */
    vsubpd  %ymm1, %ymm3, %ymm3         /* (i+1) - 2a */
    vmovupd (%rdi,%rbx,8), %ymm2        /* i-1 */
    vaddpd  %ymm2, %ymm3, %ymm3         /* + (i-1) */
    vmulpd  %ymm8, %ymm3, %ymm3         /* t1 */

    vmovupd (%r12,%rbx,8), %ymm4        /* j+1 */
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd (%rax,%rbx,8), %ymm2        /* j-1 */
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm8, %ymm4, %ymm4         /* t2 */
    vaddpd  %ymm4, %ymm3, %ymm3         /* t1 + t2 */

    vmovupd 8(%rcx,%rbx,8), %ymm4       /* k+1 */
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd -8(%rcx,%rbx,8), %ymm2      /* k-1 */
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm8, %ymm4, %ymm4         /* t3 */
    vaddpd  %ymm4, %ymm3, %ymm3         /* (t1 + t2) + t3 */

    vaddpd  %ymm0, %ymm3, %ymm3         /* + a */
    vmovupd %ymm3, (%rdx,%rbx,8)

    add  $4, %rbx
    jmp  .Lvec

    /* scalar tail: remaining k while t <= 0 */
.Ltail:
    test %rbx, %rbx
    jg   .Lrowdone

    vmovsd (%rcx,%rbx,8), %xmm0         /* a */
    vaddsd %xmm0, %xmm0, %xmm1          /* 2a */

    vmovsd (%rbp,%rbx,8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vmovsd (%rdi,%rbx,8), %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmulsd %xmm8, %xmm3, %xmm3          /* t1 */

    vmovsd (%r12,%rbx,8), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd (%rax,%rbx,8), %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    vmulsd %xmm8, %xmm4, %xmm4          /* t2 */
    vaddsd %xmm4, %xmm3, %xmm3

    vmovsd 8(%rcx,%rbx,8), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vmovsd -8(%rcx,%rbx,8), %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    vmulsd %xmm8, %xmm4, %xmm4          /* t3 */
    vaddsd %xmm4, %xmm3, %xmm3

    vaddsd %xmm0, %xmm3, %xmm3          /* + a */
    vmovsd %xmm3, (%rdx,%rbx,8)

    add  $1, %rbx
    jmp  .Ltail

.Lrowdone:
    inc  %r14
    cmp  (%rsp), %r14
    jle  .Lj

    inc  %r13
    cmp  (%rsp), %r13
    jle  .Li

    /* one half-step done: swap roles of A and B */
    xchg %r8, %r9
    dec  %r15
    jnz  .Lstep

.Ldone:
    vzeroupper
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
