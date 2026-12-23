/* bicg.S - BiCG kernel implementation (AT&T syntax) */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Load seventh argument r from stack */
    movq    8(%rsp), %r10          /* r -> %r10 */

    /* Save used non-volatile registers if any (none used) */

    /* Step 1: Clear s (m elements) */
    xorl    %eax, %eax
    movq    %rcx, %r11             /* save s pointer in r11 (caller-saved, ok) */
    je      .clear_scalar           /* if m == 0 (but m>=1), but safe */

    /* vector clear for multiples of 4 */
    movq    %rdi, %rax             /* m -> rax */
    andq    $-4, %rax             /* rax = m & -4 (multiple of 4) */
    jz      .clear_scalar           /* if no vector part */

    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r11, %rcx             /* s pointer */
    xorl    %edx, %edx             /* offset = 0 */
.clear_vector:
    vmovupd %ymm0, (%rcx,%rdx)
    addq    $32, %rdx
    cmpq    %rax, %rdx
    jl      .clear_vector

.clear_scalar:
    /* scalar tail */
    movq    %rax, %rdx             /* start offset for scalar (m & -4) */
    movq    %rdi, %rax             /* m */
.clear_scalar_loop:
    cmpq    %rax, %rdx
    jge     .clear_done
    movq    $0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .clear_scalar_loop
.clear_done:

    /* Step 2: Main row loop */
    movq    %rsi, %rcx             /* n -> rcx (row counter) */
    movq    %rdx, %rsi             /* A pointer (was in rdx) */
    /* Now: rdi=m, rcx=n, rsi=A, r11=s, r8=q, r9=p, r10=r */

    /* Compute row stride in bytes = 8*m */
    movq    %rdi, %rax             /* m */
    shlq    $3, %rax               /* m*8 */

    /* Compute r11 = m & -4 (vector count * 4) */
    movq    %rdi, %r11
    andq    $-4, %r11

    xorl    %r14d, %r14d           /* row index i (use caller-saved) */
    movq    %rsi, %r15             /* save A base (caller-saved) */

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
    vmovupd (%r11,%rdx,8), %ymm6   /* load s[j..j+3] */
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rdx,8)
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
    cmpq    %rdi, %rdx
    jge     .store_q

.scalar_loop:
    /* sum = sum + A[i][j]*p[j] */
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   (%r9,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    /* s[j] += A[i][j] * r[i] */
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   %xmm3, %xmm1          /* r[i] is in low of xmm3 */
    addsd   (%r11,%rdx,8), %xmm1
    movsd   %xmm1, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .scalar_loop

.store_q:
    /* store q[i] = total */
    movsd   %xmm0, (%r8)

    /* advance pointers */
    addq    %rax, %rsi            /* A += m*8 */
    addq    $8, %r10              /* r++ */
    addq    $8, %r8               /* q++ */
    decq    %rcx                  /* n-- */
    jmp     .row_loop

.done:
    vzeroupper
    ret

    .size bicg, .-bicg
