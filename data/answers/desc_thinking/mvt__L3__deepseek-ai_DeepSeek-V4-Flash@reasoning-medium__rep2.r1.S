/* mvt.S - matrix-vector transpose multiply */
.text
.globl mvt
.type mvt, @function

mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          /* n */
    movq %rsi, %r12          /* x1 */
    movq %rdx, %r13          /* x2 */
    movq %rcx, %r14          /* y_1 */
    movq %r8,  %r15          /* y_2 */
    movq %r9,  %r11          /* A row pointer */

    xorl %r10d, %r10d        /* i = 0 */

.Louter_loop:
    cmpq %rbx, %r10
    jae .Ldone

    vbroadcastsd (%r15, %r10, 8), %ymm5   /* y_2[i] broadcast */

    vxorpd %ymm0, %ymm0, %ymm0   /* vector accumulator = 0 */

    xorl %r8d, %r8d              /* j = 0 */

.Linner_loop:
    movq %rbx, %r9
    subq %r8, %r9
    cmpq $4, %r9
    jb .Ltail_start

    vmovupd (%r11), %ymm1
    vmovupd (%r14, %r8, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmulpd %ymm5, %ymm1, %ymm3
    vmovupd (%r13, %r8, 8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %r8, 8)

    addq $32, %r11
    addq $4, %r8
    jmp .Linner_loop

.Ltail_start:
    vxorpd %xmm7, %xmm7, %xmm7   /* scalar tail accumulator */

.Ltail_loop:
    cmpq %rbx, %r8
    jae .Ltail_done

    /* x1 contribution: A[i][j] * y_1[j] */
    movsd (%r11), %xmm1
    movsd (%r14, %r8, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm7

    /* x2 contribution: A[i][j] * y_2[i] */
    movsd (%r11), %xmm1
    movsd (%r15, %r10, 8), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%r13, %r8, 8), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, (%r13, %r8, 8)

    inc %r8
    addq $8, %r11
    jmp .Ltail_loop

.Ltail_done:
    /* Reduce 4-lane vector accumulator in ymm0 to scalar */
    vextractf128 $1, %ymm0, %xmm1
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vaddsd %xmm7, %xmm0, %xmm0

    /* x1[i] += dot */
    movsd (%r12, %r10, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r12, %r10, 8)

    inc %r10
    jmp .Louter_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size mvt, .-mvt
