    .text
    .globl gemver
    .type gemver, @function

/* 
void gemver(long n, double alpha, double beta, 
            double *A, const double *u1, const double *v1, 
            const double *u2, const double *v2, 
            double *w, double *x, const double *y, const double *z)
*/

gemver:
    /* At entry: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, 
       r8=u2, r9=v2, stack: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z */
    
    pushq   %rbp
    movq    %rsp, %rbp
    /* Now stack alignment: after pushq %rbp, %rsp is 8 mod 16 */
    
    pushq   %rbx         /* -8(%rbp) */
    pushq   %r12         /* -16(%rbp) */
    pushq   %r13         /* -24(%rbp) */
    pushq   %r14         /* -32(%rbp) */
    pushq   %r15         /* -40(%rbp) */
    /* Now we have 6 pushes total (including rbp), so %rsp is 8 mod 16 again */
    /* Need 8 more bytes to be 16-byte aligned */
    subq    $56, %rsp    /* align to 16, total 64 bytes local storage */
    /* %rsp is now 0 mod 16 */

    /* Stack arguments now at:
       8(%rbp)  = w
       16(%rbp) = x
       24(%rbp) = y
       32(%rbp) = z
    */

    movq    %rdi, %r15        /* n */
    movq    %rsi, %r12        /* A */
    movq    %rdx, %r13        /* u1 */
    movq    %rcx, %r14        /* v1 */

    movsd   %xmm0, -48(%rbp)  /* store alpha */
    movsd   %xmm1, -56(%rbp)  /* store beta */

    /* Load pointers from stack */
    movq    8(%rbp), %rbx     /* w */
    movq    16(%rbp), %rcx    /* x */
    movq    24(%rbp), %rdx    /* y */
    movq    32(%rbp), %rsi    /* z */

    /* --- Step 1: A = A + u1*v1^T + u2*v2^T --- */
    /* Loop over rows i */
    xorq    %r10, %r10        /* i = 0 */
.Lrow_loop:
    cmpq    %r15, %r10
    jge     .Lrow_loop_done

    /* row offset = i*n */
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %r11   /* A_row = A + i*n */

    /* load u1[i], u2[i] */
    movsd   (%r13,%r10,8), %xmm2   /* u1i */
    movsd   (%r8,%r10,8), %xmm3    /* u2i */

    /* Broadcast to vector */
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5

    /* Loop over columns, 4 at a time */
    xorq    %r9, %r9            /* j = 0 */
.Lcol_loop:
    leaq    (%r11,%r9,8), %rax    /* A[i*n + j] address */
    cmpq    %r15, %r9
    jge     .Lcol_loop_done

    /* Check if we have at least 4 elements left */
    movq    %r15, %rdi
    subq    %r9, %rdi
    cmpq    $4, %rdi
    jl      .Lscalar_tail

    /* Vectorized 4 columns */
    vmovupd (%rax), %ymm6          /* A[j..j+3] */
    
    /* load v1[j..j+3] and v2[j..j+3] */
    vmovupd (%r14,%r9,8), %ymm7    /* v1 */
    vmovupd (%r8,%r9,8), %ymm8     /* v2 */
    vmulpd  %ymm4, %ymm7, %ymm9    /* u1i * v1 */
    vaddpd  %ymm9, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm8, %ymm9    /* u2i * v2 */
    vaddpd  %ymm9, %ymm6, %ymm6
    
    vmovupd %ymm6, (%rax)          /* store back */
    addq    $4, %r9
    jmp     .Lcol_loop

.Lscalar_tail:
    /* scalar loop for remaining <4 elements */
.Lscalar_loop:
    cmpq    %r15, %r9
    jge     .Lcol_loop_done

    movsd   (%rax), %xmm6          /* A[i,j] */
    movsd   (%r14,%r9,8), %xmm7    /* v1[j] */
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   (%r8,%r9,8), %xmm7     /* v2[j] */
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%rax)

    incq    %r9
    addq    $8, %rax
    jmp     .Lscalar_loop

.Lcol_loop_done:
    incq    %r10
    jmp     .Lrow_loop

.Lrow_loop_done:

    /* --- Step 2: x = x + beta * A^T * y + z --- */

    /* First compute A^T * y into a temporary vector */
    /* Allocate space on stack for temp vector of n doubles */
    movq    %r15, %rax
    shlq    $3, %rax
    subq    %rax, %rsp            /* allocate temp */
    /* Realign to 16 bytes */
    andq    $-16, %rsp
    movq    %rsp, %r8             /* r8 = temp vector */

    /* temp = 0 */
    xorq    %r9, %r9
.Lzero_temp:
    cmpq    %r15, %r9
    jge     .Lzero_done
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r8,%r9,8)
    incq    %r9
    jmp     .Lzero_temp
.Lzero_done:

    /* temp[j] = sum_i A[i*n + j] * y[i] */
    /* Loop over i rows */
    xorq    %r10, %r10
.Ltrans_i:
    cmpq    %r15, %r10
    jge     .Ltrans_done

    /* load y[i] */
    movsd   (%rdx,%r10,8), %xmm0   /* yi */

    /* row offset = i*n */
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %r11    /* A_row */

    /* broadcast yi */
    vbroadcastsd %xmm0, %ymm1

    /* loop over j, 4 at a time */
    xorq    %r9, %r9
.Ltrans_j:
    cmpq    %r15, %r9
    jge     .Ltrans_j_done

    movq    %r15, %rdi
    subq    %r9, %rdi
    cmpq    $4, %rdi
    jl      .Ltrans_j_scalar

    vmovupd (%r11,%r9,8), %ymm2    /* A[i,j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2    /* * yi */
    vmovupd (%r8,%r9,8), %ymm3     /* temp[j..j+3] */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r9,8)
    addq    $4, %r9
    jmp     .Ltrans_j

.Ltrans_j_scalar:
.Ltrans_j_sloop:
    cmpq    %r15, %r9
    jge     .Ltrans_j_done
    movsd   (%r11,%r9,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r8,%r9,8), %xmm2
    movsd   %xmm2, (%r8,%r9,8)
    incq    %r9
    jmp     .Ltrans_j_sloop

.Ltrans_j_done:
    incq    %r10
    jmp     .Ltrans_i

.Ltrans_done:

    /* Now: x = x + beta * temp + z */
    movsd   -56(%rbp), %xmm5      /* beta */
    vbroadcastsd %xmm5, %ymm4

    xorq    %r9, %r9
.Lx_update:
    cmpq    %r15, %r9
    jge     .Lx_update_done
    movq    %r15, %rdi
    subq    %r9, %rdi
    cmpq    $4, %rdi
    jl      .Lx_update_scalar

    vmovupd (%r8,%r9,8), %ymm0    /* temp[j..] */
    vmulpd  %ymm4, %ymm0, %ymm0   /* beta*temp */
    vmovupd (%rcx,%r9,8), %ymm1   /* x[j..] */
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd (%rsi,%r9,8), %ymm2   /* z[j..] */
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r9,8)
    addq    $4, %r9
    jmp     .Lx_update

.Lx_update_scalar:
.Lx_update_sloop:
    cmpq    %r15, %r9
    jge     .Lx_update_done
    movsd   (%r8,%r9,8), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   (%rcx,%r9,8), %xmm0
    addsd   (%rsi,%r9,8), %xmm0
    movsd   %xmm0, (%rcx,%r9,8)
    incq    %r9
    jmp     .Lx_update_sloop

.Lx_update_done:

    /* --- Step 3: w = w + alpha * A * x_update --- */
    /* Note: we need updated x, which is already in place in [x] */

    movsd   -48(%rbp), %xmm5      /* alpha */
    vbroadcastsd %xmm5, %ymm4

    xorq    %r10, %r10
.Lw_i:
    cmpq    %r15, %r10
    jge     .Lw_done

    /* temp_w = 0 */
    xorpd   %xmm6, %xmm6

    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %r11   /* A_row */

    xorq    %r9, %r9
.Lw_j:
    cmpq    %r15, %r9
    jge     .Lw_j_done
    movsd   (%r11,%r9,8), %xmm0   /* A[i,j] */
    mulsd   (%rcx,%r9,8), %xmm0   /* * x[j] */
    addsd   %xmm0, %xmm6
    incq    %r9
    jmp     .Lw_j
.Lw_j_done:
    /* w[i] = w[i] + alpha * sum */
    mulsd   %xmm5, %xmm6
    addsd   (%rbx,%r10,8), %xmm6
    movsd   %xmm6, (%rbx,%r10,8)

    incq    %r10
    jmp     .Lw_i
.Lw_done:

    /* Cleanup stack */
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
