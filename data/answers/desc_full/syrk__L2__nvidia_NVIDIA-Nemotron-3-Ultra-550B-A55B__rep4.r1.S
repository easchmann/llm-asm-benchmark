/* 
 * SYRK: C = alpha * A * A^T + beta * C  (lower triangle only)
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * x86-64 assembly, GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX instructions (no AVX-512).
 */
 
 .text
 .globl syrk
 .type syrk, @function
 
syrk:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp            /* space for alpha, beta (16 bytes) + padding */

    /* Store alpha and beta from xmm0, xmm1 to stack */
    movsd   %xmm0, (%rsp)        /* alpha */
    movsd   %xmm1, 8(%rsp)       /* beta */

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r14           /* n */
    movq    %rsi, %r15           /* m */
    movq    %rdx, %r13           /* C */
    movq    %rcx, %r12           /* A */

    /* Outer loop over i = 0 .. n-1 */
    xorq    %rbx, %rbx           /* i = 0 */
i_loop:
    cmpq    %r14, %rbx
    jge     i_loop_end

    /* Compute base pointers for row i of A and C */
    movq    %rbx, %rax
    imulq   %r15, %rax           /* rax = i * m */
    leaq    (%r12,%rax,8), %rdi  /* rdi = A + i*m*8 = A_i_base */

    movq    %rbx, %rax
    imulq   %r14, %rax           /* rax = i * n */
    leaq    (%r13,%rax,8), %rsi  /* rsi = C + i*n*8 = C_i_base */

    /* Inner loop over j = 0 .. i */
    xorq    %rbp, %rbp           /* j = 0 */
j_loop:
    cmpq    %rbx, %rbp
    jg      j_loop_end

    /* Compute base pointer for row j of A */
    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %r8   /* r8 = A_j_base */

    /* Dot product of A_i and A_j (length m) */
    vxorpd  %ymm2, %ymm2, %ymm2  /* accumulator = 0 */

    /* Vectorized loop over k (step 4) */
    movq    %r15, %rcx
    shrq    $2, %rcx             /* rcx = m / 4 */
    testq   %rcx, %rcx
    jz      vec_loop_end

    movq    %rdi, %r9            /* r9 = current A_i pointer */
    movq    %r8,  %r10           /* r10 = current A_j pointer */

vec_loop:
    vmovupd (%r9), %ymm3         /* load 4 doubles from A_i */
    vmovupd (%r10), %ymm4        /* load 4 doubles from A_j */
    vmulpd  %ymm3, %ymm4, %ymm5  /* element-wise multiply */
    vaddpd  %ymm5, %ymm2, %ymm2  /* accumulate */

    addq    $32, %r9             /* advance by 4*8 = 32 bytes */
    addq    $32, %r10
    decq    %rcx
    jnz     vec_loop

vec_loop_end:
    /* Horizontal sum of the 4 partial sums in ymm2 */
    vextractf128 $1, %ymm2, %xmm3   /* extract high 128 bits (lanes 2,3) */
    vaddpd      %xmm3, %xmm2, %xmm2 /* add low and high -> [p0+p2, p1+p3] */
    vhaddpd     %xmm2, %xmm2, %xmm2 /* hadd -> both lanes = total sum */

    /* Handle remainder elements (m % 4) */
    movq    %r15, %rdx
    andq    $3, %rdx             /* rdx = m % 4 */
    testq   %rdx, %rdx
    jz      rem_done

    vxorpd  %xmm3, %xmm3, %xmm3  /* scalar accumulator for remainder */
rem_loop:
    vmovsd  (%r9), %xmm4         /* load one double from A_i */
    vmovsd  (%r10), %xmm5        /* load one double from A_j */
    vmulsd  %xmm4, %xmm5, %xmm4  /* multiply */
    vaddsd  %xmm4, %xmm3, %xmm3  /* accumulate */

    addq    $8, %r9
    addq    $8, %r10
    decq    %rdx
    jnz     rem_loop

rem_done:
    /* Add remainder to total sum (in low lane of xmm2) */
    vaddsd  %xmm3, %xmm2, %xmm2

    /* Load C[i][j] */
    vmovsd  (%rsi,%rbp,8), %xmm3

    /* C = beta * C */
    vmovsd  8(%rsp), %xmm4       /* beta */
    mulsd   %xmm4, %xmm3

    /* sum = alpha * sum */
    vmovsd  (%rsp), %xmm4        /* alpha */
    mulsd   %xmm4, %xmm2         /* multiply low lane (the sum) */

    /* C += alpha * sum */
    addsd   %xmm2, %xmm3

    /* Store updated C[i][j] */
    vmovsd  %xmm3, (%rsi,%rbp,8)

    /* Next j */
    incq    %rbp
    jmp     j_loop

j_loop_end:
    /* Next i */
    incq    %rbx
    jmp     i_loop

i_loop_end:
    /* Clean up AVX upper state to avoid transition penalties */
    vzeroupper

    /* Epilogue */
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

 .size syrk, .-syrk
