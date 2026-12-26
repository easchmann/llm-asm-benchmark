/* void heat3d(long tsteps, long n, double *A, double *B)
   3D heat-equation stencil. rdi=tsteps, rsi=n, rdx=A, rcx=B.
   Runs 2*tsteps half-steps, swapping source/dest each half-step,
   so the sequence A->B, B->A, ... matches the reference exactly. */
    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                    /* slot for 8*n */

    addq %rdi, %rdi                  /* half-step count = 2*tsteps */
    movq %rsi, %rax
    imulq %rsi, %rax                 /* n*n */
    leaq 0(,%rax,8), %r15            /* r15 = 8*n*n (bytes per i-plane) */
    leaq 0(,%rsi,8), %rax
    movq %rax, (%rsp)                /* 8*n (bytes per j-line) */

    vbroadcastsd .LC0(%rip), %ymm15  /* 0.125 in every lane */

.Lhalf:
    movq $1, %r8                     /* i = 1 */
.Li:
    leaq -1(%rsi), %r11
    cmpq %r11, %r8
    jge .Lidone                      /* i <= n-2 */
    movq $1, %r9                     /* j = 1 */
.Lj:
    leaq -1(%rsi), %r11
    cmpq %r11, %r9
    jge .Ljdone                      /* j <= n-2 */

    /* byte offset of element (i,j,0): i*8*n*n + j*8*n */
    movq %r8, %r11
    imulq %r15, %r11
    movq (%rsp), %rax
    imulq %r9, %rax
    addq %rax, %r11

    leaq (%rdx,%r11), %rax           /* src centre line */
    leaq (%rcx,%r11), %r14           /* dst centre line */
    movq %rax, %rbx
    subq %r15, %rbx                  /* line i-1 */
    movq %rax, %rbp
    addq %r15, %rbp                  /* line i+1 */
    movq %rax, %r12
    subq (%rsp), %r12                /* line j-1 */
    movq %rax, %r13
    addq (%rsp), %r13                /* line j+1 */

    leaq -2(%rsi), %r11
    andq $-4, %r11
    incq %r11                        /* vector k bound = 1+((n-2)&-4) */
    movq $1, %r10                    /* k = 1 */
.Lvec:
    cmpq %r11, %r10
    jge .Lvdone
    vmovupd (%rax,%r10,8), %ymm0     /* c */
    vaddpd %ymm0, %ymm0, %ymm1       /* c+c */
    vmovupd (%rbp,%r10,8), %ymm2     /* i+1 */
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%rbx,%r10,8), %ymm2, %ymm2   /* d_i */
    vmovupd (%r13,%r10,8), %ymm3     /* j+1 */
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%r12,%r10,8), %ymm3, %ymm3   /* d_j */
    vmovupd 8(%rax,%r10,8), %ymm4    /* k+1 */
    vsubpd %ymm1, %ymm4, %ymm4
    vaddpd -8(%rax,%r10,8), %ymm4, %ymm4 /* d_k */
    vmulpd %ymm15, %ymm2, %ymm2      /* c + 0.125*d_i */
    vaddpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm15, %ymm3, %ymm3      /* + 0.125*d_j */
    vaddpd %ymm2, %ymm3, %ymm2
    vmulpd %ymm15, %ymm4, %ymm4      /* + 0.125*d_k */
    vaddpd %ymm2, %ymm4, %ymm2
    vmovupd %ymm2, (%r14,%r10,8)
    addq $4, %r10
    jmp .Lvec
.Lvdone:
    leaq -1(%rsi), %r11              /* scalar k bound = n-1 */
.Lscal:
    cmpq %r11, %r10
    jge .Lkdone
    vmovsd (%rax,%r10,8), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1
    vmovsd (%rbp,%r10,8), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rbx,%r10,8), %xmm2, %xmm2
    vmovsd (%r13,%r10,8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%r12,%r10,8), %xmm3, %xmm3
    vmovsd 8(%rax,%r10,8), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%rax,%r10,8), %xmm4, %xmm4
    vmulsd %xmm15, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm15, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    vmulsd %xmm15, %xmm4, %xmm4
    vaddsd %xmm2, %xmm4, %xmm2
    vmovsd %xmm2, (%r14,%r10,8)
    incq %r10
    jmp .Lscal
.Lkdone:
    incq %r9
    jmp .Lj
.Ljdone:
    incq %r8
    jmp .Li
.Lidone:
    xchgq %rdx, %rcx                 /* swap source and destination */
    decq %rdi
    jne .Lhalf

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125
