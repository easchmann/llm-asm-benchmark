/*  heat3d: x86-64 AVX, System V ABI
 *  void heat3d(long tsteps, long n, double *A, double *B)
 *
 *  Element (i,j,k) of an array lives at ((i*n + j)*n + k) * 8 bytes.
 *  Each tstep is two identical half steps that write the interior of the
 *  destination from the source, so we simply run 2*tsteps half steps and
 *  swap the source and destination pointers after every one of them.
 */

        .section .rodata
        .align 32
.Lc125:
        .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = number of half steps = 2 * tsteps */
        leaq    (%rdi,%rdi), %rdi

        /* r15 = 8*n*n = size of one i-plane in bytes */
        movq    %rsi, %r15
        imulq   %rsi, %r15
        salq    $3, %r15

        /* ymm15 = 0.125 broadcast */
        vmovupd .Lc125(%rip), %ymm15

.Lhalf:
        /* r8 is used as 8*n scratch here */
        leaq    (,%rsi,8), %r8
        /* rax = src line (1,1,0) */
        leaq    (%rdx,%r15), %rax
        addq    %r8, %rax
        /* r14 = dst line (1,1,0) */
        leaq    (%rcx,%r15), %r14
        addq    %r8, %r14
        /* rbp = src line (2,1,0)  (i+1) */
        leaq    (%rax,%r15), %rbp
        /* rbx = src line (0,1,0)  (i-1) */
        movq    %rax, %rbx
        subq    %r15, %rbx
        /* r12 = src line (1,0,0)  (j-1) */
        movq    %rax, %r12
        subq    %r8, %r12
        /* r13 = src line (1,2,0)  (j+1) */
        leaq    (%rax,%r8), %r13

        leaq    -2(%rsi), %r9           /* i counter = n-2 */
.Li:
        leaq    -2(%rsi), %r11          /* j counter = n-2 */
.Lj:
        movq    $1, %r10                /* k = 1 */

        /* vector part: (n-2)/4 chunks of four points */
        leaq    -2(%rsi), %r8
        shrq    $2, %r8
        testq   %r8, %r8
        jz      .Ltail
.Lvec:
        vmovupd (%rax,%r10,8), %ymm0    /* centre c */
        vaddpd  %ymm0, %ymm0, %ymm7     /* 2*c */
        vmovupd (%rbp,%r10,8), %ymm1
        vsubpd  %ymm7, %ymm1, %ymm1
        vmovupd (%rbx,%r10,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1     /* d_i */
        vmovupd (%r13,%r10,8), %ymm3
        vsubpd  %ymm7, %ymm3, %ymm3
        vmovupd (%r12,%r10,8), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3     /* d_j */
        vmovupd 8(%rax,%r10,8), %ymm5
        vsubpd  %ymm7, %ymm5, %ymm5
        vmovupd -8(%rax,%r10,8), %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5     /* d_k */
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%r10,8)

        addq    $4, %r10
        decq    %r8
        jnz     .Lvec

.Ltail:
        /* scalar part: (n-2) & 3 remaining points */
        leaq    -2(%rsi), %r8
        andq    $3, %r8
        testq   %r8, %r8
        jz      .Ljnext
.Lscalar:
        vmovsd  (%rax,%r10,8), %xmm0    /* centre c */
        vaddsd  %xmm0, %xmm0, %xmm7     /* 2*c */
        vmovsd  (%rbp,%r10,8), %xmm1
        vsubsd  %xmm7, %xmm1, %xmm1
        vmovsd  (%rbx,%r10,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1     /* d_i */
        vmovsd  (%r13,%r10,8), %xmm3
        vsubsd  %xmm7, %xmm3, %xmm3
        vmovsd  (%r12,%r10,8), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3     /* d_j */
        vmovsd  8(%rax,%r10,8), %xmm5
        vsubsd  %xmm7, %xmm5, %xmm5
        vmovsd  -8(%rax,%r10,8), %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5     /* d_k */
        vmulsd  %xmm15, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%r10,8)

        incq    %r10
        decq    %r8
        jnz     .Lscalar

.Ljnext:
        /* advance all seven line pointers to the next j: +8*n bytes */
        leaq    (%rax,%rsi,8), %rax
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%rbp,%rsi,8), %rbp
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r13,%rsi,8), %r13
        leaq    (%r14,%rsi,8), %r14
        decq    %r11
        jnz     .Lj

        /* next i: from line (i,n-1) to line (i+1,1) is 2 lines = 2*8*n */
        leaq    (,%rsi,8), %r8
        addq    %r8, %r8
        addq    %r8, %rax
        addq    %r8, %rbx
        addq    %r8, %rbp
        addq    %r8, %r12
        addq    %r8, %r13
        addq    %r8, %r14
        decq    %r9
        jnz     .Li

        /* swap source and destination */
        movq    %rdx, %r8
        movq    %rcx, %rdx
        movq    %r8, %rcx
        decq    %rdi
        jnz     .Lhalf

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
