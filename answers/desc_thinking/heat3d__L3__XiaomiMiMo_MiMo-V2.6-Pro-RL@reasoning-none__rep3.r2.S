        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rax                    /* stack alignment padding */

        movq    %rsi, %r13              /* r13 = n                   */
        movq    %rdx, %r14              /* r14 = A                   */
        movq    %rcx, %r15              /* r15 = B                   */

        testq   %rdi, %rdi
        jle     .Lexit
        cmpq    $3, %r13
        jl      .Lexit

        /* byte strides */
        movq    %r13, %r10
        imulq   $8, %r10                /* r10 = n*8    (j stride)   */
        movq    %r10, %r11
        imulq   %r13, %r11              /* r11 = n*n*8  (i stride)   */
        leaq    -2(%r13), %rbx          /* rbx = n-2   (last interior) */

        /* 0.125 constant */
        movabsq $0x3FC0000000000000, %rax
        movq    %rax, %xmm0

.Ltstep:
        movq    $2, %r13                /* sweeps remaining */
.Lsweep:
        movq    $1, %r12                /* i */
.Li:
        cmpq    %rbx, %r12
        jg      .Li_end

        movq    $1, %rax                /* j */
.Lj:
        cmpq    %rbx, %rax
        jg      .Lj_end

        /* row byte offset = i*(n*n*8) + j*(n*8) */
        movq    %r12, %rdx
        imulq   %r11, %rdx
        movq    %rax, %rcx
        imulq   %r10, %rcx
        addq    %rcx, %rdx
        leaq    (%r14,%rdx), %r8        /* r8 = &src[i,j,0] */
        leaq    (%r15,%rdx), %r9        /* r9 = &dst[i,j,0] */

        movq    $1, %rcx                /* k */
.Lk:
        cmpq    %rbx, %rcx
        jg      .Lk_end

        leaq    (%r8,%rcx,8), %rdx      /* rdx = &src[i,j,k] */
        vmovsd  (%rdx), %xmm3           /* self               */
        vaddsd  %xmm3, %xmm3, %xmm2     /* 2*self             */

        /* ---- axis i ---- */
        movq    %rdx, %rsi
        subq    %r11, %rsi
        vmovsd  (%rsi), %xmm5           /* src[i-1,j,k]       */
        addq    %r11, %rsi
        addq    %r11, %rsi
        vmovsd  (%rsi), %xmm4           /* src[i+1,j,k]       */
        vaddsd  %xmm5, %xmm4, %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5     /* i-axis 2nd diff   */

        /* ---- axis j ---- */
        movq    %rdx, %rsi
        subq    %r10, %rsi
        vmovsd  (%rsi), %xmm6           /* src[i,j-1,k]       */
        addq    %r10, %rsi
        addq    %r10, %rsi
        vmovsd  (%rsi), %xmm4           /* src[i,j+1,k]       */
        vaddsd  %xmm6, %xmm4, %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm5

        /* ---- axis k ---- */
        vmovsd  -8(%rdx), %xmm6         /* src[i,j,k-1]       */
        vmovsd   8(%rdx), %xmm4         /* src[i,j,k+1]       */
        vaddsd  %xmm6, %xmm4, %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm5

        /* dst = self + 0.125 * diff */
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmovsd  %xmm5, (%r9,%rcx,8)

        addq    $1, %rcx
        jmp     .Lk
.Lk_end:
        addq    $1, %rax
        jmp     .Lj
.Lj_end:
        addq    $1, %r12
        jmp     .Li
.Li_end:
        /* swap src and dst for the second sweep */
        movq    %r14, %rdx
        movq    %r15, %r14
        movq    %rdx, %r15

        subq    $1, %r13
        jne     .Lsweep

        subq    $1, %rdi
        jg      .Ltstep

.Lexit:
        vzeroupper
        popq    %rax
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d
