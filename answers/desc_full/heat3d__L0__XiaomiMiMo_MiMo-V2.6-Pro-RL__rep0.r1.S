        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * SysV ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Layout: element (i,j,k) is at base + 8*((i*n + j)*n + k).
 *   k stride = 8, j stride = 8*n, i stride = 8*n*n.
 *
 * Per point (c = src(i,j,k)):
 *   u = (src(i+1,j,k)   - 2*c) + src(i-1,j,k)
 *   v = (src(i,j+1,k)   - 2*c) + src(i,j-1,k)
 *   w = (src(i,j,k+1)   - 2*c) + src(i,j,k-1)
 *   dst(i,j,k) = ((0.125*u + 0.125*v) + 0.125*w) + c
 * (exactly the C evaluation order).
 *
 * Registers
 *   rax =  8*n   (j stride)          r8  = -8*n
 *   r10 =  8*n*n (i stride)          r9  = -8*n*n
 *   r15 =  n-2   (number of inner k) rbx = tsteps
 *   rdx =  base of the array read    rcx = (base written) - (base read)
 *   rbp = &src(i,0,0)   rsi = &src(i,j,k)   rdi = &dst(i,j,k)
 *   r11 = i counter, r12 = j counter, r13 = vector counter, r14 = scalar tail
 *   ymm15/xmm15 = broadcast 0.125
 *   (%rsp)   = phase counter (2 sweeps per time step)
 *   8(%rsp)  = saved &src(i,j,0)
 */
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lret
        cmpq    $3, %rsi
        jl      .Lret

        movq    %rsi, %rax
        salq    $3, %rax                 /* rax = 8*n           */
        movq    %rsi, %r10
        imulq   %rsi, %r10
        salq    $3, %r10                 /* r10 = 8*n*n         */
        leaq    -2(%rsi), %r15           /* r15 = n-2           */
        movq    %rdi, %rbx               /* rbx = tsteps        */
        movq    %rax, %r8
        negq    %r8                      /* r8  = -8*n          */
        movq    %r10, %r9
        negq    %r9                      /* r9  = -8*n*n        */
        subq    %rdx, %rcx               /* rcx = B - A         */
        subq    $16, %rsp
        vbroadcastsd .Lc125(%rip), %ymm15

        .p2align 4
.Ltstep:
        movl    $2, (%rsp)               /* two sweeps per step */

.Lphase:
        leaq    (%rdx,%r10), %rbp        /* rbp = &src(1,0,0)   */
        movq    %r15, %r11               /* i counter           */
.Liloop:
        leaq    (%rbp,%rax), %rsi        /* rsi = &src(i,1,0)   */
        movq    %r15, %r12               /* j counter           */
.Ljloop:
        leaq    (%rsi,%rcx), %rdi        /* rdi = &dst(i,j,0)   */
        movq    %rsi, 8(%rsp)            /* remember row start  */
        addq    $8, %rsi                 /* rsi = &src(i,j,1)   */
        addq    $8, %rdi                 /* rdi = &dst(i,j,1)   */
        movq    %r15, %r13
        shrq    $2, %r13                 /* 4 k's per vector    */
        movq    %r15, %r14
        andq    $3, %r14                 /* scalar remainder    */
        testq   %r13, %r13
        jz      .Ltail

        .p2align 5
.Lvec:
        /* centre and the six neighbours, 4 k-values at a time */
        vmovupd  (%rsi),        %ymm0    /* src(i,j,k..k+3)     */
        vmovupd  -8(%rsi),      %ymm1    /* src(i,j,k-1..k+2)   */
        vmovupd  8(%rsi),       %ymm2    /* src(i,j,k+1..k+4)   */
        vmovupd  (%rsi,%r8),    %ymm3    /* src(i,j-1,k..k+3)   */
        vmovupd  (%rsi,%rax),   %ymm4    /* src(i,j+1,k..k+3)   */
        vmovupd  (%rsi,%r9),    %ymm5    /* src(i-1,j,k..k+3)   */
        vmovupd  (%rsi,%r10),   %ymm6    /* src(i+1,j,k..k+3)   */

        vaddpd   %ymm0, %ymm0,  %ymm7    /* 2*c                 */
        vsubpd   %ymm7, %ymm6,  %ymm8
        vaddpd   %ymm5, %ymm8,  %ymm8    /* u                   */
        vsubpd   %ymm7, %ymm4,  %ymm9
        vaddpd   %ymm3, %ymm9,  %ymm9    /* v                   */
        vsubpd   %ymm7, %ymm2,  %ymm10
        vaddpd   %ymm1, %ymm10, %ymm10   /* w                   */
        vmulpd   %ymm15,%ymm8,  %ymm8    /* 0.125*u             */
        vmulpd   %ymm15,%ymm9,  %ymm9    /* 0.125*v             */
        vmulpd   %ymm15,%ymm10, %ymm10   /* 0.125*w             */
        vaddpd   %ymm9, %ymm8,  %ymm8
        vaddpd   %ymm10,%ymm8,  %ymm8
        vaddpd   %ymm0, %ymm8,  %ymm8    /* + c                 */
        vmovupd  %ymm8, (%rdi)

        addq     $32, %rsi
        addq     $32, %rdi
        decq     %r13
        jnz      .Lvec

.Ltail:
        testq    %r14, %r14
        jz       .Ljk
.Lsv:
        vmovsd  (%rsi),        %xmm0
        vmovsd  -8(%rsi),      %xmm1
        vmovsd  8(%rsi),       %xmm2
        vmovsd  (%rsi,%r8),    %xmm3
        vmovsd  (%rsi,%rax),   %xmm4
        vmovsd  (%rsi,%r9),    %xmm5
        vmovsd  (%rsi,%r10),   %xmm6

        vaddsd  %xmm0, %xmm0,  %xmm7
        vsubsd  %xmm7, %xmm6,  %xmm8
        vaddsd  %xmm5, %xmm8,  %xmm8    /* u   */
        vsubsd  %xmm7, %xmm4,  %xmm9
        vaddsd  %xmm3, %xmm9,  %xmm9    /* v   */
        vsubsd  %xmm7, %xmm2,  %xmm10
        vaddsd  %xmm1, %xmm10, %xmm10   /* w   */
        vmulsd  %xmm15,%xmm8,  %xmm8
        vmulsd  %xmm15,%xmm9,  %xmm9
        vmulsd  %xmm15,%xmm10, %xmm10
        vaddsd  %xmm9, %xmm8,  %xmm8
        vaddsd  %xmm10,%xmm8,  %xmm8
        vaddsd  %xmm0, %xmm8,  %xmm8
        vmovsd  %xmm8, (%rdi)

        addq    $8, %rsi
        addq    $8, %rdi
        decq    %r14
        jnz     .Lsv

.Ljk:
        movq    8(%rsp), %rsi            /* back to the row start */
        addq    %rax, %rsi               /* next j                */
        decq    %r12
        jnz     .Ljloop
        addq    %r10, %rbp               /* next i                */
        decq    %r11
        jnz     .Liloop

        addq    %rcx, %rdx               /* read base = other array */
        negq    %rcx                     /* swap read/write roles   */
        decl    (%rsp)
        jnz     .Lphase
        decq    %rbx
        jnz     .Ltstep

        addq    $16, %rsp
.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.Lc125:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
