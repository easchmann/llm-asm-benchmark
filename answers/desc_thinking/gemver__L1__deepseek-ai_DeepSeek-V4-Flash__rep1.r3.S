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

    /* Save parameters in callee-saved registers */
    movq  %rdi, %r12          /* n */
    movq  %rsi, %r13          /* A */
    movq  %rdx, %r14          /* u1 */
    movq  %rcx, %r15          /* v1 */
    movq  %r8,  %rbx          /* u2 */
    movq  %r9,  %rsi          /* v2 */

    /* Load stack arguments */
    movq  16(%rbp), %rcx      /* w   */
    movq  24(%rbp), %rdx      /* x   */
    movq  32(%rbp), %r8       /* y   */
    movq  40(%rbp), %r9       /* z   */

    /* Save alpha and beta on stack for later use */
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)

    /* ---- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---- */
    xorl  %r10d, %r10d        /* i = 0 */
.L1_loop_i:
    cmpq  %r12, %r10
    jge   .L1_done_i

    /* compute row offset = i*n */
    movq  %r10, %rax
    imulq %r12, %rax
    leaq  (%r13,%rax,8), %r11  /* row pointer in A */

    /* load u1[i], u2[i] */
    movsd (%r14,%r10,8), %xmm2  /* u1[i] */
    movsd (%rbx,%r10,8), %xmm3  /* u2[i] */

    xorl  %eax, %eax           /* j = 0 */
.L1_loop_j:
    /* Check if we can process 4 elements */
    leaq  4(%rax), %rdi
    cmpq  %r12, %rdi
    jg    .L1_handle_remainder

    /* process 4 j's at a time */
    movq  %r15, %rdi           /* &v1[0] */
    addq  %rax, %rdi
    imulq $8, %rdi, %rdi       /* scale by 8 */
    vmovupd (%r15,%rax,8), %ymm6  /* v1[j..j+3] */
    vmovupd (%rsi,%rax,8), %ymm7  /* v2[j..j+3] */

    vbroadcastsd %xmm4, %ymm4  /* u1[i] repeated - need to reload */
    vbroadcastsd %xmm5, %ymm5  /* u2[i] repeated */
    
    /* reload u1[i], u2[i] since xmm4/xmm5 got clobbered */
    movsd (%r14,%r10,8), %xmm2
    movsd (%rbx,%r10,8), %xmm3
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5

    vmovupd (%r11,%rax,8), %ymm8

    vmulpd %ymm4, %ymm6, %ymm9
    vmulpd %ymm5, %ymm7, %ymm10
    vaddpd %ymm9, %ymm10, %ymm11
    vaddpd %ymm11, %ymm8, %ymm12
    vmovupd %ymm12, (%r11,%rax,8)

    addq  $4, %rax
    jmp   .L1_loop_j

.L1_handle_remainder:
    /* Handle remaining elements one by one */
    cmpq  %r12, %rax
    jge   .L1_next_i

    movsd (%r14,%r10,8), %xmm13
    movsd (%rbx,%r10,8), %xmm14
    movsd (%r15,%rax,8), %xmm15
    movsd (%rsi,%rax,8), %xmm0

    mulsd %xmm15, %xmm13
    mulsd %xmm0, %xmm14
    addsd %xmm14, %xmm13

    movsd (%r11,%rax,8), %xmm1
    addsd %xmm13, %xmm1
    movsd %xmm1, (%r11,%rax,8)

    incq  %rax
    jmp   .L1_handle_remainder

.L1_next_i:
    incq  %r10
    jmp   .L1_loop_i
.L1_done_i:

    /* ---- Phase 2: x[i] += beta * sum_j A[j][i] * y[j] ---- */
    movsd -16(%rbp), %xmm0    /* beta */

    xorl  %r10d, %r10d
.L2_loop_i:
    cmpq  %r12, %r10
    jge   .L2_done

    vxorpd %xmm1, %xmm1, %xmm1
    xorl  %eax, %eax
.L2_loop_j:
    cmpq  %r12, %rax
    jge   .L2_done_j
    movq  %rax, %r9
    imulq %r12, %r9
    addq  %r10, %r9
    movsd (%r13,%r9,8), %xmm2
    movsd (%r8,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %rax
    jmp   .L2_loop_j
.L2_done_j:
    mulsd %xmm0, %xmm1
    movsd (%rdx,%r10,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%r10,8)
    incq  %r10
    jmp   .L2_loop_i
.L2_done:

    /* ---- Phase 3: x[i] += z[i] ---- */
    xorl  %eax, %eax
.L3_loop:
    cmpq  %r12, %rax
    jge   .L3_done
    movsd (%rdx,%rax,8), %xmm0
    addsd (%r9,%rax,8), %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    incq  %rax
    jmp   .L3_loop
.L3_done:

    /* ---- Phase 4: w[i] += alpha * sum_j A[i][j] * x[j] ---- */
    movsd -8(%rbp), %xmm0    /* alpha */
    xorl  %r10d, %r10d
.L4_loop_i:
    cmpq  %r12, %r10
    jge   .L4_done

    movq  %r10, %rax
    imulq %r12, %rax
    leaq  (%r13,%rax,8), %r11

    vxorpd %xmm1, %xmm1, %xmm1
    xorl  %eax, %eax
.L4_loop_j:
    cmpq  %r12, %rax
    jge   .L4_done_j
    movsd (%r11,%rax,8), %xmm2
    movsd (%rdx,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %rax
    jmp   .L4_loop_j
.L4_done_j:
    mulsd %xmm0, %xmm1
    movsd (%rcx,%r10,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r10,8)
    incq  %r10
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
