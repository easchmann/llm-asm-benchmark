.section .text
.globl spmv
.type spmv, @function
spmv:
    /* System V AMD64 ABI register mapping:
     * rdi = nrows
     * rsi = ncols
     * rdx = rowptr
     * rcx = col
     * r8  = val
     * r9  = x
     * [rsp+8] = y (7th argument on stack)
     */

    /* Prologue: Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into non-volatile registers for the main loop */
    movq    %rdi, %r12        /* r12 = nrows */
    movq    %rdx, %r13        /* r13 = rowptr */
    movq    %rcx, %r14        /* r14 = col */
    movq    %r8,  %r15        /* r15 = val */
    movq    %r9,  %rbp        /* rbp = x (base address) */
    movq    56(%rsp), %rbx    /* rbx = y (56 = 6*8 saved regs + 8 return addr) */

    /* Initialize loop counter i = 0 */
    xorq    %rax, %rax        /* rax = i */

.L_outer_loop:
    cmpq    %r12, %rax
    jge     .L_outer_end      /* if (i >= nrows) break */

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r13, %rax, 8), %rdi      /* rdi = rowptr[i] (start index) */
    movq    8(%r13, %rax, 8), %rsi     /* rsi = rowptr[i+1] (end index) */

    /* Check for empty row */
    cmpq    %rsi, %rdi
    jge     .L_row_empty       /* if (start >= end) row is empty */

    /* Initialize accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0.0 (accumulator) */

    /* Align rdi (start index) to 4 for AVX loop (process 4 doubles per iter) */
    testq   $3, %rdi
    jz      .L_vec_loop_entry

.L_scalar_prologue:
    /* Scalar iteration: y[i] += val[k] * x[col[k]] */
    movq    (%r14, %rdi, 8), %rdx       /* rdx = col[k] */
    vmovsd  (%r15, %rdi, 8), %xmm1      /* xmm1 = val[k] */
    vmulsd  (%rbp, %rdx, 8), %xmm1, %xmm1 /* xmm1 *= x[col[k]] */
    vaddsd  %xmm1, %xmm0, %xmm0         /* accumulate (low 64 bits of ymm0) */
    incq    %rdi
    cmpq    %rsi, %rdi
    jge     .L_store_result
    testq   $3, %rdi
    jnz     .L_scalar_prologue

.L_vec_loop_entry:
    /* Vectorized loop: process 4 elements per iteration */
    /* Requires: rdi % 4 == 0, rdi < rsi */
    /* We check if at least 4 elements remain: rdi + 4 <= rsi */
    leaq    4(%rdi), %rdx
    cmpq    %rsi, %rdx
    jg      .L_scalar_epilogue  /* Not enough for full vector iter */

.L_vec_loop:
    /* Indices k, k+1, k+2, k+3 are in rdi, rdi+1, rdi+2, rdi+3 */
    /* Load col[k..k+3] (4 x 64-bit integers) */
    vmovdqu (%r14, %rdi, 8), %ymm1     /* ymm1 = col[k..k+3] (4 qwords) */

    /* Load val[k..k+3] (4 x double) - aligned load since rdi % 4 == 0 */
    vmovapd (%r15, %rdi, 8), %ymm2     /* ymm2 = val[k..k+3] */

    /* Extract column indices to GPRs for scalar x loads (gather not in AVX2) */
    vmovq   %xmm1, %rdx                /* col[k] */
    vpextrq $1, %xmm1, %r8             /* col[k+1] */
    vpextrq $2, %xmm1, %r9             /* col[k+2] */
    vpextrq $3, %xmm1, %r10            /* col[k+3] */

    /* Load x[col[k]] ... x[col[k+3]] into xmm3 */
    vmovsd  (%rbp, %rdx, 8), %xmm3     /* xmm3[0] = x[col[k]] */
    vmovsd  (%rbp, %r8, 8), %xmm4
    vinsertf128 $1, %xmm4, %ymm3, %ymm3 /* xmm3[1] = x[col[k+1]] (high 64 bits of low 128) */
    vmovsd  (%rbp, %r9, 8), %xmm4
    vinsertf128 $1, %xmm4, %ymm3, %ymm3 /* This is wrong, need to insert into lane 2 */
    /* Correct sequence using vinsertpd for explicit lane insertion into xmm/ymm */
    /* Let's restart the xmm3 construction using vinsertpd (AVX1) which allows immediate lane control */
    /* vinsertpd $imm8, src, dst -> dst[imm8&3] = src[0] */
    vmovsd  (%rbp, %rdx, 8), %xmm3     /* lane 0 */
    vmovsd  (%rbp, %r8, 8), %xmm4
    vinsertpd $0x10, %xmm4, %xmm3, %xmm3 /* lane 1 (imm8=0x10 -> 01 00 00 0) */
    vmovsd  (%rbp, %r9, 8), %xmm4
    vinsertpd $0x20, %xmm4, %xmm3, %xmm3 /* lane 2 (imm8=0x20 -> 10 00 00 0) */
    vmovsd  (%rbp, %r10, 8), %xmm4
    vinsertpd $0x30, %xmm4, %xmm3, %xmm3 /* lane 3 (imm8=0x30 -> 11 00 00 0) */

    /* Broadcast xmm3 (4 doubles) to ymm3 (duplicate low 128 to high 128) */
    vperm2f128 $0, %ymm3, %ymm3, %ymm3

    /* Multiply: ymm2 (val) * ymm3 (x) -> ymm4 */
    vmulpd  %ymm3, %ymm2, %ymm4

    /* Accumulate: ymm0 += ymm4 */
    vaddpd  %ymm4, %ymm0, %ymm0

    /* Next iteration */
    addq    $4, %rdi
    leaq    4(%rdi), %rdx
    cmpq    %rsi, %rdx
    jle     .L_vec_loop

.L_scalar_epilogue:
    /* Process remaining 1, 2, or 3 elements */
    cmpq    %rsi, %rdi
    jge     .L_hadd_store

.L_scalar_epilogue_loop:
    movq    (%r14, %rdi, 8), %rdx
    vmovsd  (%r15, %rdi, 8), %xmm1
    vmulsd  (%rbp, %rdx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdi
    cmpq    %rsi, %rdi
    jl      .L_scalar_epilogue_loop

.L_hadd_store:
    /* Horizontal add of ymm0 (4 doubles) -> scalar */
    /* ymm0 = [a3, a2, a1, a0] */
    vhaddpd %ymm0, %ymm0, %ymm0      /* -> [a3+a2, a1+a0, a3+a2, a1+a0] */
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 /* swap 128-bit lanes */
    vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0[0] = (a0+a1)+(a2+a3) */

    /* Store result */
    vmovsd  %xmm0, (%rbx, %rax, 8)

    jmp     .L_next_row

.L_row_empty:
    /* Empty row: y[i] = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %rax, 8)

.L_next_row:
    incq    %rax
    jmp     .L_outer_loop

.L_store_result:
    /* Horizontal add and store for scalar-only accumulation */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %rax, 8)
    jmp     .L_next_row

.L_outer_end:
    /* Epilogue: Restore registers and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
