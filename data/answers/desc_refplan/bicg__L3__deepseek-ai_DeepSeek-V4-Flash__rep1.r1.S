/* bicg.S - BiCG kernel implementation (AT&T syntax) */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Load seventh argument r from stack */
    movq    8(%rsp), %r10          /* r -> %r10 */

    /* Save non-volatile registers we'll use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve arguments in callee-saved registers */
    movq    %rdi, %r12             /* m */
    movq    %rsi, %r13             /* n */
    movq    %rdx, %r14             /* A base */
    movq    %rcx, %r15             /* s base */
    /* r8 = q, r9 = p, r10 = r */

    /* Step 1: Clear s (m elements) */
    xorl    %eax, %eax
    movq    %r12, %rbx             /* m -> rbx */
    
    /* Vector clear for multiples of 4 */
    movq    %r12, %rax
    andq    $-4, %rax             /* rax = m & -4 */
    jz      .clear_scalar
    
    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx             /* offset = 0 */
.clear_vector:
    vmovupd %ymm0, (%r15,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .clear_vector

.clear_scalar:
    movq    %rax, %rdx             /* start offset = m & -4 */
.clear_scalar_loop:
    cmpq    %r12, %rdx
    jge     .clear_done
    movq    $0, (%r15,%rdx,8)
    incq    %rdx
    jmp     .clear_scalar_loop
.clear_done:

    /* Step 2: Main row loop */
    /* r12=m, r13=n, r14=A, r15=s, r8=q, r9=p, r10=r */
    
    /* Compute row stride in bytes = 8*m */
    movq    %r12, %rax
    shlq    $3, %rax               /* rax = m*8 */
    movq    %rax, %rbx             /* save row stride */

    /* Compute r11 = m & -4 (vector count * 4) */
    movq    %r12, %r11
    andq    $-4, %r11

    /* Set up row loop */
    movq    %r13, %rcx             /* row counter = n */
    movq    %r14, %rsi             /* A pointer */
    
.row_loop:
    cmpq    $0, %rcx
    je      .done

    /* ymm2 = 0, ymm3 = r[i] broadcast */
    vpxor   %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3     /* r[i] broadcast */

    /* vector part: j = 0 to r11 */
    xorl    %edx, %edx             /* j = 0 */
    cmpq    $0, %r11
    je      .vector_done

.vector_loop:
    /* load A[i][j..j+3] into ymm4 */
    vmovupd (%rsi,%rdx,8), %ymm4
    /* ymm5 = p[j..j+3] */
    vmovupd (%r9,%rdx,8), %ymm5
    /* ymm2 += A*p */
    vmulpd  %ymm5, %ymm4, %ymm5   /* ymm5 = A*p */
    vaddpd  %ymm5, %ymm2, %ymm2
    /* s[j..j+3] += A * r[i] */
    vmulpd  %ymm3, %ymm4, %ymm5   /* ymm5 = A*r[i] */
    vmovupd (%r15,%rdx,8), %ymm6   /* load s[j..j+3] */
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rdx,8)
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jl      .vector_loop

.vector_done:
    /* reduce ymm2 to scalar (horizontal sum) */
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm7
    vaddsd  %xmm2, %xmm7, %xmm0   /* low 64 of ymm2 + low 64 of ymm7 */

    /* scalar tail: j from r11 to m-1 */
    movq    %r11, %rdx
    cmpq    %r12, %rdx
    jge     .store_q

.scalar_loop:
    /* sum = sum + A[i][j]*p[j] */
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   (%r9,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    /* s[j] += A[i][j] * r[i] */
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   %xmm3, %xmm1          /* r[i] is in low of xmm3 */
    addsd   (%r15,%rdx,8), %xmm1
    movsd   %xmm1, (%r15,%rdx,8)
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .scalar_loop

.store_q:
    /* store q[i] = total */
    movsd   %xmm0, (%r8)

    /* advance pointers */
    addq    %rbx, %rsi            /* A += m*8 */
    addq    $8, %r10              /* r++ */
    addq    $8, %r8               /* q++ */
    decq    %rcx                  /* n-- */
    jmp     .row_loop

.done:
    vzeroupper
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
