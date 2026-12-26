/*
 * void heat3d(long tsteps, long n, double *A, *B);
 *
 * Joint stencil:  (i,j,k) is at byte offset 8*((i*n + j)*n + k) = di*i + dj*j + 8*k
 *                 di = 8*n*n (plane stride), dj = 8*n (row stride), 8 (k stride)
 *
 * Register allocation (leaf function, SysV):
 *   %rbx  = dj                 %r12 =  di
 *   %r13  = -dj                %r14 = -di
 *   %r15  = D   = (dst base) - (src base)   (negated at the end of each half step)
 *   %r11  = src base           %rbp = m = n-2
 *   %r10  = remaining half steps (2*tsteps at entry)
 *   innermost:  %r9  plane base, %rsi row pointer (element i,j,k=1),
 *               %rdi %r8 i/j counters, %rax walking vector pointer,
 *               %rcx vector counter, %rdx scalar tail counter
 *   %ymm10 = 0.125
 *
 * Neighbour addresses use base+index addressing with the small displacement
 * 0/-8/+8, so no large displacement is needed for dj/di.
 */

        .file   "heat3d.S"
        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        subq    $8, %rsp                /* keep %rsp 16-byte aligned */

        cmpq    $1, %rdi                /* tsteps < 1 -> nothing to do */
        jl      .Ldone
        cmpq    $3, %rsi                /* n < 3 -> no interior point */
        jl      .Ldone

        leaq    (,%rsi,8), %rbx         /* rbx = dj = 8*n                  */
        movq    %rsi, %rax
        imulq   %rbx, %rax              /* rax = di = 8*n*n                */
        movq    %rax, %r12              /* r12 =  di                       */
        movq    %rax, %r14
        negq    %r14                    /* r14 = -di                       */
        movq    %rbx, %r13
        negq    %r13                    /* r13 = -dj                       */
        movq    %rcx, %r15
        subq    %rdx, %r15              /* r15 = D = B - A                 */
        movq    %rdx, %r11              /* r11 = source base = A           */
        leaq    -2(%rsi), %rbp          /* rbp = m = n-2                   */
        leaq    (%rdi,%rdi), %r10       /* r10 = 2*tsteps half steps       */
        vbroadcastsd .LC0(%rip), %ymm10 /* ymm10 = 0.125                   */

.Shalf:                                 /* one half step: src -> dst       */
        leaq    (%r11,%r12), %r9        /* plane i = 1 of the source       */
        movq    %rbp, %rdi              /* i counter = m                   */
.Li:
        leaq    8(%r9,%rbx), %rsi       /* & src(i, 1, k=1)                */
        movq    %rbp, %r8               /* j counter = m                   */
.Lj:
        movq    %rbp, %rcx
        shrq    $2, %rcx                /* rcx = vcount = m/4              */
        movq    %rsi, %rax              /* walk the row in 32 byte chunks  */
        testq   %rcx, %rcx
        je      .Ltail                  /* no full vector available        */

        .p2align 4
.Lvec:
        /* centre = (%rax) ; k-1 = -8(%rax) ; k+1 = 8(%rax)
           j-1 = (%rax,%r13)  j+1 = (%rax,%rbx)
           i-1 = (%rax,%r14)  i+1 = (%rax,%r12)
           dst = (%rax,%r15)                              */
        vmovupd -8(%rax), %ymm1         /* k-1                            */
        vmovupd  0(%rax), %ymm0         /* centre                         */
        vmovupd  8(%rax), %ymm2         /* k+1                            */
        vmovupd  0(%rax,%r13), %ymm3    /* j-1                            */
        vmovupd  0(%rax,%rbx), %ymm4    /* j+1                            */
        vmovupd  0(%rax,%r14), %ymm5    /* i-1                            */
        vmovupd  0(%rax,%r12), %ymm6    /* i+1                            */
        vaddpd   %ymm0, %ymm0, %ymm8    /* t = 2.0 * centre (exact)       */
        vsubpd   %ymm8, %ymm1, %ymm1
        vaddpd   %ymm2, %ymm1, %ymm1    /* dk = (k-1 - 2c) + k+1          */
        vsubpd   %ymm8, %ymm3, %ymm3
        vaddpd   %ymm4, %ymm3, %ymm3    /* dj = (j-1 - 2c) + j+1          */
        vsubpd   %ymm8, %ymm5, %ymm5
        vaddpd   %ymm6, %ymm5, %ymm5    /* di = (i-1 - 2c) + i+1          */
        vaddpd   %ymm3, %ymm1, %ymm1
        vaddpd   %ymm5, %ymm1, %ymm1    /* acc = dk + dj + di             */
        vmulpd   %ymm10, %ymm1, %ymm1   /* acc = acc * 0.125              */
        vaddpd   %ymm0, %ymm1, %ymm1    /* result = centre + acc          */
        vmovupd  %ymm1, 0(%rax,%r15)    /* store to B(i,j,k..k+3)         */
        addq     $32, %rax
        decq     %rcx
        jnz      .Lvec

.Ltail:                                 /* scalar remainder of the row    */
        movq    %rbp, %rdx
        andq    $3, %rdx
        testq   %rdx, %rdx
        je      .Lrow
.Lts:
        vmovsd  -8(%rax), %xmm1
        vmovsd   0(%rax), %xmm0
        vmovsd   8(%rax), %xmm2
        vmovsd   0(%rax,%r13), %xmm3
        vmovsd   0(%rax,%rbx), %xmm4
        vmovsd   0(%rax,%r14), %xmm5
        vmovsd   0(%rax,%r12), %xmm6
        vaddsd  %xmm0, %xmm0, %xmm8
        vsubsd  %xmm8, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vsubsd  %xmm8, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm8, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 0(%rax,%r15)
        addq    $8, %rax
        decq    %rdx
        jnz     .Lts

.Lrow:                                  /* next row of this plane         */
        addq    %rbx, %rsi              /* rsi += dj                      */
        decq    %r8
        jnz     .Lj
        addq    %r12, %r9               /* next plane                     */
        decq    %rdi
        jnz     .Li

        /* next half step: roles of the two arrays are exchanged           */
        leaq    (%r11,%r15), %r11       /* src = src + D                  */
        negq    %r15                    /* D = -D                         */
        decq    %r10
        jnz     .Shalf

.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section        .rodata
        .p2align        3
.LC0:
        .double 0.125
