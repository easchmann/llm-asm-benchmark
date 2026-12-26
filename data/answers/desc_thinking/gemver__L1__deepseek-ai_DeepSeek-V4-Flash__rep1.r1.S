/* gemver.S - x86-64 AT&T syntax implementation */
.globl gemver

.text

gemver:
    pushq %rbp
    movq  %rsp, %rbp

    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       stack args (from rbp+16):
         16(%rbp) = w
         24(%rbp) = x
         32(%rbp) = y
         40(%rbp) = z
    */

    /* Save n and A in callee-saved registers */
    movq  %rdi, %r10          /* n */
    movq  %rsi, %r11          /* A */

    /* Save u1, v1, u2, v2 in callee-saved */
    movq  %rdx, %r12          /* u1 */
    movq  %rcx, %r13          /* v1 */
    movq  %r8,  %r14          /* u2 */
    movq  %r9,  %r15          /* v2 */

    /* Stack arguments already in original stack frame */
    movq  16(%rbp), %rbx      /* w   */
    movq  24(%rbp), %rcx      /* x   */
    movq  32(%rbp), %rdx      /* y   */
    movq  40(%rbp), %rsi      /* z   */

    /* Save alpha and beta on stack for later use */
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -56(%rbp)

    /* ---- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---- */
    xorl  %r8d, %r8d          /* i = 0 */
.L1_loop_i:
    cmpq  %r10, %r8
    jge   .L1_done_i

    /* compute row offset = i*n */
    movq  %r8, %rax
    imulq %r10, %rax
    leaq  (%r11,%rax,8), %r9   /* row pointer in A */

    /* load u1[i], u2[i] */
    movsd (%r12,%r8,8), %xmm2  /* u1[i] */
    movsd (%r14,%r8,8), %xmm3  /* u2[i] */

    /* broadcast them to vectors */
    vbroadcastsd %xmm2, %ymm4  /* u1[i] repeated */
    vbroadcastsd %xmm3, %ymm5  /* u2[i] repeated */

    xorl  %eax, %eax           /* j = 0 */
.L1_loop_j:
    cmpq  %r10, %rax
    jge   .L1_done_j

    /* process 4 j's at a time */
    leaq  (%r13,%rax,8), %rdi   /* &v1[j] */
    leaq  (%r15,%rax,8), %rsi   /* &v2[j] */

    vmovupd (%rdi), %ymm6
    vmovupd (%rsi), %ymm7

    vmovupd (%r9,%rax,8), %ymm8

    vmulpd %ymm4, %ymm6, %ymm9
    vmulpd %ymm5, %ymm7, %ymm10
    vaddpd %ymm9, %ymm10, %ymm11
    vaddpd %ymm11, %ymm8, %ymm12
    vmovupd %ymm12, (%r9,%rax,8)

    addq  $4, %rax
    jmp   .L1_loop_j

.L1_done_j:
    /* handle remainder */
    movq  %r10, %rax
    andq  $3, %rax
    testq %rax, %rax
    jz    .L1_next_i

    movq  %r10, %rsi
    subq  %rax, %rsi           /* j0 = n - (n%4) */
.L1_rem_j:
    cmpq  %r10, %rsi
    jge   .L1_next_i

    movsd (%r12,%r8,8), %xmm13
    movsd (%r14,%r8,8), %xmm14
    movsd (%r13,%rsi,8), %xmm15
    movsd (%r15,%rsi,8), %xmm0

    mulsd %xmm15, %xmm13
    mulsd %xmm0, %xmm14
    addsd %xmm14, %xmm13

    movsd (%r9,%rsi,8), %xmm1
    addsd %xmm13, %xmm1
    movsd %xmm1, (%r9,%rsi,8)

    incq  %rsi
    jmp   .L1_rem_j

.L1_next_i:
    incq  %r8
    jmp   .L1_loop_i
.L1_done_i:

    /* ---- Phase 2: x[i] += beta * sum_j A[j][i] * y[j] ---- */
    movq  16(%rbp), %rbx       /* reload w  */
    movq  24(%rbp), %rcx       /* reload x  */
    movq  32(%rbp), %rdx       /* reload y  */
    movq  40(%rbp), %rsi       /* reload z  */

    vmovsd -56(%rbp), %xmm0    /* beta */

    xorl  %r8d, %r8d
.L2_loop_i:
    cmpq  %r10, %r8
    jge   .L2_done

    vxorpd %xmm1, %xmm1, %xmm1
    xorl  %eax, %eax
.L2_loop_j:
    cmpq  %r10, %rax
    jge   .L2_done_j
    movq  %rax, %r9
    imulq %r10, %r9
    addq  %r8, %r9
    movsd (%r11,%r9,8), %xmm2
    movsd (%rdx,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %rax
    jmp   .L2_loop_j
.L2_done_j:
    mulsd %xmm0, %xmm1
    movsd (%rcx,%r8,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r8,8)
    incq  %r8
    jmp   .L2_loop_i
.L2_done:

    /* ---- Phase 3: x[i] += z[i] ---- */
    xorl  %eax, %eax
.L3_loop:
    cmpq  %r10, %rax
    jge   .L3_done
    movsd (%rcx,%rax,8), %xmm0
    addsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    incq  %rax
    jmp   .L3_loop
.L3_done:

    /* ---- Phase 4: w[i] += alpha * sum_j A[i][j] * x[j] ---- */
    vmovsd -48(%rbp), %xmm0    /* alpha */
    xorl  %r8d, %r8d
.L4_loop_i:
    cmpq  %r10, %r8
    jge   .L4_done

    movq  %r8, %rax
    imulq %r10, %rax
    leaq  (%r11,%rax,8), %r9

    vxorpd %xmm1, %xmm1, %xmm1
    xorl  %eax, %eax
.L4_loop_j:
    cmpq  %r10, %rax
    jge   .L4_done_j
    movsd (%r9,%rax,8), %xmm2
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %rax
    jmp   .L4_loop_j
.L4_done_j:
    mulsd %xmm0, %xmm1
    movsd (%rbx,%r8,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rbx,%r8,8)
    incq  %r8
    jmp   .L4_loop_i
.L4_done:

    /* restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gemver, .-gemver
