/* File: mvt.S */
.text
.globl mvt
.type mvt, @function

mvt:
    /* Save callee-saved registers we use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments into persistent registers */
    movq %rdi, %rbx          /* rbx = n */
    movq %rsi, %r12          /* r12 = x1 */
    movq %rdx, %r13          /* r13 = x2 */
    movq %rcx, %r14          /* r14 = y_1 */
    movq %r8,  %r15          /* r15 = y_2 */
    movq %r9,  %r11          /* r11 = A (current row pointer) */

    xorl %r10d, %r10d        /* i = 0 */

.Louter_loop:
    cmpq %rbx, %r10          /* i < n ? */
    jae .Lend_outer

    /* Broadcast y_2[i] for x2 updates */
    vbroadcastsd (%r15, %r10, 8), %ymm5

    /* Zero the vector accumulator for the dot product */
    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = acc */

    xorl %r8d, %r8d          /* j = 0 */

.Linner_loop:
    /* remaining = n - j */
    movq %rbx, %r9
    subq %r8, %r9
    cmpq $4, %r9
    jb .Ltail_start

    /* Process 4 doubles at a time */
    vmovupd (%r11), %ymm1           /* ymm1 = A[i][j..j+3] */
    vmovupd (%r14, %r8, 8), %ymm2   /* ymm2 = y_1[j..j+3] */
    vmulpd %ymm1, %ymm2, %ymm3      /* ymm3 = A * y_1 */
    vaddpd %ymm3, %ymm0, %ymm0      /* acc += A * y_1 */

    vmulpd %ymm5, %ymm1, %ymm3      /* ymm3 = A * y_2[i] (broadcast) */
    vmovupd (%r13, %r8, 8), %ymm4   /* ymm4 = x2[j..j+3] */
    vaddpd %ymm3, %ymm4, %ymm4      /* x2 += A * y_2[i] */
    vmovupd %ymm4, (%r13, %r8, 8)

    addq $32, %r11          /* advance A row pointer by 4 doubles */
    addq $4, %r8            /* j += 4 */
    jmp .Linner_loop

.Ltail_start:
    /* Handle remaining columns with scalar code */
    vxorpd %xmm7, %xmm7, %xmm7      /* xmm7 = tail accumulator */

.Ltail_loop:
    cmpq %rbx, %r8                  /* j < n ? */
    jae .Ltail_done

    /* x1 contribution */
    movsd (%r11), %xmm1             /* a = A[i][j] */
    movsd (%r14, %r8, 8), %xmm2     /* y_1[j] */
    mulsd %xmm2, %xmm1              /* a * y_1[j] */
    addsd %xmm1, %xmm7              /* tail_sum += a * y_1[j] */

    /* x2 contribution */
    movsd (%r11), %xmm1             /* reload a */
    movsd (%r15, %r10, 8), %xmm2    /* y_2[i] */
    mulsd %xmm2, %xmm1              /* a * y_2[i] */
    movsd (%r13, %r8, 8), %xmm3     /* x2[j] */
    addsd %xmm1, %xmm3
    movsd %xmm3, (%r13, %r8, 8)     /* store x2[j] */

    inc %r8
    addq $8, %r11
    jmp .Ltail_loop

.Ltail_done:
    /* Reduce the vector accumulator in ymm0 to a scalar in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0      /* low lane: (a0+a1, a2+a3) */
    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = high 128 bits (a2,a3) */
    vhaddpd %xmm1, %xmm1, %xmm1      /* xmm1 low = a2+a3 */
    vaddsd %xmm1, %xmm0, %xmm0       /* xmm0 = (a0+a1)+(a2+a3) */

    vaddsd %xmm7, %xmm0, %xmm0       /* add scalar tail sum */

    /* Update x1[i] */
    movsd (%r12, %r10, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r12, %r10, 8)

    inc %r10                        /* i++ */
    jmp .Louter_loop

.Lend_outer:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size mvt, .-mvt
