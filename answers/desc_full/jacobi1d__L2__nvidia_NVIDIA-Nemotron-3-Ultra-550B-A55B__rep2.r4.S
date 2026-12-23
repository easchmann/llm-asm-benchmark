.code64
.section .rodata
.align 32
one_third:
    .quad 0x3fd5555555555555   # 1.0/3.0 as IEEE-754 double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    vbroadcastsd one_third(%rip), %ymm4   /* %ymm4 = [1/3, 1/3, 1/3, 1/3] */
    vmovsd one_third(%rip), %xmm5         /* %xmm5 = 1/3 (scalar) */

    testq %rdi, %rdi
    jz .Lend

.Louter:
    /* ---------- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---------- */
    movq %rsi, %rax
    subq $2, %rax               /* n-2 */
    shrq $2, %rax               /* (n-2)/4  -> number of 4-element vectors */
    
    movq $1, %r8                /* i = 1 (initialize loop index) */
    testq %rax, %rax
    jz .Lscalar_B

.Lvec_B:
    vmovupd -8(%rdx,%r8,8), %ymm0    /* A[i-1] */
    vmovupd (%rdx,%r8,8), %ymm1      /* A[i]   */
    vmovupd 8(%rdx,%r8,8), %ymm2     /* A[i+1] */
    vaddpd %ymm1, %ymm0, %ymm0       /* %ymm0 = A[i-1] + A[i] */
    vaddpd %ymm2, %ymm0, %ymm0       /* %ymm0 += A[i+1] */
    vmulpd %ymm4, %ymm0, %ymm0       /* %ymm0 *= 1/3 */
    vmovupd %ymm0, (%rcx,%r8,8)      /* B[i] */
    addq $4, %r8
    decq %rax
    jnz .Lvec_B

.Lscalar_B:
    movq %rsi, %r9
    subq $2, %r9                /* %r9 = n-2 (last interior index) */
    cmpq %r8, %r9
    jl .Lphase1_done            /* if r8 > r9, no scalar work */
.Lscalar_B_loop:
    vmovsd -8(%rdx,%r8,8), %xmm0
    vaddsd (%rdx,%r8,8), %xmm0, %xmm0
    vaddsd 8(%rdx,%r8,8), %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r8,8)
    incq %r8
    cmpq %r8, %r9
    jge .Lscalar_B_loop

.Lphase1_done:
    /* ---------- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---------- */
    movq %rsi, %rax
    subq $2, %rax
    shrq $2, %rax
    
    movq $1, %r8                /* i = 1 (re-initialize loop index) */
    testq %rax, %rax
    jz .Lscalar_A

.Lvec_A:
    vmovupd -8(%rcx,%r8,8), %ymm0    /* B[i-1] */
    vmovupd (%rcx,%r8,8), %ymm1      /* B[i]   */
    vmovupd 8(%rcx,%r8,8), %ymm2     /* B[i+1] */
    vaddpd %ymm1, %ymm0, %ymm0       /* %ymm0 = B[i-1] + B[i] */
    vaddpd %ymm2, %ymm0, %ymm0       /* %ymm0 += B[i+1] */
    vmulpd %ymm4, %ymm0, %ymm0       /* %ymm0 *= 1/3 */
    vmovupd %ymm0, (%rdx,%r8,8)      /* A[i] */
    addq $4, %r8
    decq %rax
    jnz .Lvec_A

.Lscalar_A:
    movq %rsi, %r9
    subq $2, %r9
    cmpq %r8, %r9
    jl .Lphase2_done
.Lscalar_A_loop:
    vmovsd -8(%rcx,%r8,8), %xmm0
    vaddsd (%rcx,%r8,8), %xmm0, %xmm0
    vaddsd 8(%rcx,%r8,8), %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%r8,8)
    incq %r8
    cmpq %r8, %r9
    jge .Lscalar_A_loop

.Lphase2_done:
    decq %rdi
    jnz .Louter

.Lend:
    ret

.size jacobi1d, .-jacobi1d
