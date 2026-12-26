.text
.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* m */
    movq    %rdx, %r14        /* C */
    movq    %rcx, %r15        /* A */

    /* Broadcast alpha and beta to caller-saved XMM registers (use xmm6, xmm7 to avoid clash with ymm0-3) */
    vmovapd %xmm0, %xmm6      /* alpha */
    vmovapd %xmm1, %xmm7      /* beta */

    /* Outer loop: i = 0 .. n-1 */
    xorq    %r8, %r8          /* i = 0 */
.loop_i:
    cmpq    %r12, %r8
    jge     .end_i

    /* Compute row_i_base = A + i * m * 8 */
    movq    %r8, %rax
    imulq   %r13, %rax        /* rax = i * m */
    leaq    (%r15,%rax,8), %r11   /* r11 = A + i*m*8 */

    /* Middle loop: j = 0 .. i */
    xorq    %r9, %r9          /* j = 0 */
.loop_j:
    cmpq    %r8, %r9
    jg      .end_j

    /* Compute row_j_base = A + j * m * 8 */
    movq    %r9, %rax
    imulq   %r13, %rax        /* rax = j * m */
    leaq    (%r15,%rax,8), %r10   /* r10 = A + j*m*8 */

    /* Initialize accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector dot product accumulator */
    vxorpd  %xmm5, %xmm5, %xmm5   /* scalar dot product accumulator */
    xorq    %rax, %rax            /* k = 0 */

    /* Check if vector loop can run (m >= 4) */
    cmpq    $4, %r13
    jl      .scalar_loop

    /* Vector loop limit: m-4 */
    movq    %r13, %rdx
    subq    $4, %rdx              /* rdx = m-4 */

.vec_loop:
    vmovupd (%r11,%rax,8), %ymm1  /* load A[i, k..k+3] */
    vmovupd (%r10,%rax,8), %ymm2  /* load A[j, k..k+3] */
    vmulpd  %ymm1, %ymm2, %ymm3   /* element-wise product */
    vaddpd  %ymm3, %ymm0, %ymm0   /* accumulate */
    addq    $4, %rax              /* k += 4 */
    cmpq    %rdx, %rax
    jle     .vec_loop

.scalar_loop:
    cmpq    %r13, %rax
    jge     .end_k

    vmovsd  (%r11,%rax,8), %xmm0  /* load A[i,k] */
    vmulsd  (%r10,%rax,8), %xmm0, %xmm0  /* multiply by A[j,k] */
    vaddsd  %xmm0, %xmm5, %xmm5   /* accumulate */
    incq    %rax
    jmp     .scalar_loop

.end_k:
    /* Horizontal reduction of YMM0 */
    vextractf128 $1, %ymm0, %xmm4     /* high 128 bits */
    vaddpd  %xmm4, %xmm0, %xmm0       /* add low + high */
    vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add -> [sum, sum] */
    vaddsd  %xmm0, %xmm5, %xmm5       /* add to scalar accumulator */

    /* Scale by alpha */
    vmulsd  %xmm6, %xmm5, %xmm5       /* xmm5 *= alpha */

    /* Compute C address: C + (i*n + j)*8 */
    movq    %r8, %rax
    imulq   %r12, %rax        /* rax = i * n */
    addq    %r9, %rax         /* rax = i*n + j */
    leaq    (%r14,%rax,8), %rcx   /* rcx = &C[i,j] */

    /* Load C[i,j], multiply by beta, add alpha*dot, store */
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0       /* xmm0 *= beta */
    vaddsd  %xmm5, %xmm0, %xmm0       /* xmm0 += alpha*dot */
    vmovsd  %xmm0, (%rcx)

    /* Next j */
    incq    %r9
    jmp     .loop_j

.end_j:
    /* Next i */
    incq    %r8
    jmp     .loop_i

.end_i:
    vzeroupper

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size syrk, .-syrk
