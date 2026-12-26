        .file   "jacobi2d.S"
        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* entry guards: tsteps <= 0 or n < 3 -> nothing to do */
        testq   %rdi, %rdi
        jle     .Ldone
        cmpq    $3, %rsi
        jl      .Ldone

        /* constants: %ymm7 = 0.2 (all lanes), %xmm6 = 0.2 (both 64-bit lanes) */
        vbroadcastsd    .Lc02(%rip), %ymm7
        vmovddup        .Lc02(%rip), %xmm6

        leaq    (,%rsi,8), %r14         /* r14 = S = 8*n (row stride)     */
        leaq    -2(%rsi), %r15          /* r15 = n-2 (interior extent)    */
        leaq    (%rdi,%rdi), %rbx       /* rbx = 2*tsteps sweeps          */
        movq    %rdx, %r12              /* source base = A                */
        movq    %rcx, %r13              /* dest   base = B                */

        .p2align 4
.Lsweep:
        /* running pointers for source rows i-1, i, i+1 and dest row i */
        leaq    8(%r12), %r9            /* &src[0][1]                     */
        leaq    (%r12,%r14), %rcx
        leaq    8(%rcx), %r8            /* &src[1][1]                     */
        leaq    (%rcx,%r14), %r10
        addq    $8, %r10                /* &src[2][1]                     */
        leaq    (%r13,%r14), %r11
        addq    $8, %r11                /* &dst[1][1]                     */

        movq    %r15, %rbp              /* rows = n-2                     */
        .p2align 4
.Lrow:
        movq    %r15, %rax              /* cols = n-2                     */
        cmpq    $8, %rax
        jl      .Ltail4

        .p2align 4
.Lvec8:                                 /* 8 columns: two independent 4-wide chains */
        vmovupd  (%r8), %ymm0
        vaddpd   -8(%r8), %ymm0, %ymm0  /* + left                        */
        vaddpd    8(%r8), %ymm0, %ymm0  /* + right                       */
        vaddpd   (%r9), %ymm0, %ymm0    /* + up                          */
        vaddpd   (%r10), %ymm0, %ymm0   /* + down                        */
        vmulpd   %ymm7, %ymm0, %ymm0
        vmovupd  %ymm0, (%r11)

        vmovupd  32(%r8), %ymm1
        vaddpd   24(%r8), %ymm1, %ymm1
        vaddpd   40(%r8), %ymm1, %ymm1
        vaddpd   32(%r9), %ymm1, %ymm1
        vaddpd   32(%r10), %ymm1, %ymm1
        vmulpd   %ymm7, %ymm1, %ymm1
        vmovupd  %ymm1, 32(%r11)

        addq    $64, %r8
        addq    $64, %r9
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rax
        cmpq    $8, %rax
        jge     .Lvec8

.Ltail4:                                /* 4 columns                      */
        cmpq    $4, %rax
        jl      .Ltail2
        vmovupd  (%r8), %ymm0
        vaddpd   -8(%r8), %ymm0, %ymm0
        vaddpd    8(%r8), %ymm0, %ymm0
        vaddpd   (%r9), %ymm0, %ymm0
        vaddpd   (%r10), %ymm0, %ymm0
        vmulpd   %ymm7, %ymm0, %ymm0
        vmovupd  %ymm0, (%r11)
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax

.Ltail2:                                /* 2 columns (128-bit)            */
        cmpq    $2, %rax
        jl      .Ltail1
        vmovupd  (%r8), %xmm0
        vaddpd   -8(%r8), %xmm0, %xmm0
        vaddpd    8(%r8), %xmm0, %xmm0
        vaddpd   (%r9), %xmm0, %xmm0
        vaddpd   (%r10), %xmm0, %xmm0
        vmulpd   %xmm6, %xmm0, %xmm0
        vmovupd  %xmm0, (%r11)
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        subq    $2, %rax

.Ltail1:                                /* 1 column (scalar, VEX)         */
        testq   %rax, %rax
        jz      .Lrowend
        vmovsd   (%r8), %xmm0
        vaddsd   -8(%r8), %xmm0, %xmm0
        vaddsd    8(%r8), %xmm0, %xmm0
        vaddsd   (%r9), %xmm0, %xmm0
        vaddsd   (%r10), %xmm0, %xmm0
        vmulsd   %xmm6, %xmm0, %xmm0
        vmovsd   %xmm0, (%r11)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11

.Lrowend:                               /* advance from column n-1 to next row col 1 */
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        decq    %rbp
        jnz     .Lrow

        /* end of sweep: swap source and destination for the next sweep */
        xchgq   %r12, %r13
        decq    %rbx
        jnz     .Lsweep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.Lc02:
        .quad   0x3FC999999999999A      /* double 0.2 */

        .section .note.GNU-stack,"",@progbits
