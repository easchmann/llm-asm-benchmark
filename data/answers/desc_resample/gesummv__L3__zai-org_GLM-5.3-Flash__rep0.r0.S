# gesummv: y = alpha*A*x + beta*B*x
# GNU assembler, AT&T syntax, System V x86-64
# ymm/xmm usage:
#   ymm0 : product temp          xmm10: alpha
#   ymm3 : vector accumulator    xmm11: beta
#   xmm4 : reduction result      xmm5 : scalar tail accumulator
#   xmm6 : scalar load temp      xmm7 : alpha*tmp[i] temp
#   %r13 = n        %r12 = n-4
#   %r10 = i        %rax = j
#   %r11 = current row base (A or B)
#   %r14 = current x pointer

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    push    %r15
    push    %r14
    push    %r13
    push    %r12

    movq    %rdi, %r13               /* n */
    leaq    -4(%r13), %r12           /* n - 4 */

    vmovsd  %xmm0, %xmm10            /* alpha */
    vmovsd  %xmm1, %xmm11            /* beta  */

# ------------------------------------------------------------------
# Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
# ------------------------------------------------------------------
    movq    %rsi, %r11               /* r11 = A (row base of row i) */
    xorl    %r10d, %r10d             /* i = 0 */

.LrowA:
    movq    %r8, %r14                /* x pointer */
    xorl    %eax, %eax               /* j = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3      /* vector accumulator = 0 */
    vxorpd  %xmm5, %xmm5, %xmm5      /* scalar tail accumulator = 0 */

    cmpq    %r12, %rax
    jg      .LtailA

.LvecA:
    vmovupd (%r11,%rax,8), %ymm0     /* A[i*n+j .. j+3] */
    vmulpd  (%r14,%rax,8), %ymm0, %ymm0 /* * x[j .. j+3] */
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %r12, %rax
    jle     .LvecA

.LtailA:
    cmpq    %r13, %rax
    jge     .LreduceA

.LscaA:
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  (%r14,%rax,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rax
    cmpq    %r13, %rax
    jl      .LscaA

.LreduceA:
    vhaddpd %xmm3, %xmm3, %xmm4      /* [a+b, c+d] */
    vaddsd  %xmm4, %xmm4, %xmm4      /* a+b + c+d */
    vaddsd  %xmm5, %xmm4, %xmm4      /* + scalar tail */
    vmovsd  %xmm4, (%rcx,%r10,8)     /* tmp[i] = dot */

    incq    %r10
    leaq    (%r11,%r13,8), %r11      /* advance row base by n*8 bytes */
    cmpq    %r13, %r10
    jl      .LrowA

# ------------------------------------------------------------------
# Phase 2: y[i] = beta * sum_j B[i*n+j] * x[j]  +  alpha * tmp[i]
# ------------------------------------------------------------------
    movq    %rdx, %r11               /* r11 = B (row base of row i) */
    xorl    %r10d, %r10d             /* i = 0 */

.LrowB:
    movq    %r8, %r14                /* x pointer */
    xorl    %eax, %eax               /* j = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm5, %xmm5, %xmm5

    cmpq    %r12, %rax
    jg      .LtailB

.LvecB:
    vmovupd (%r11,%rax,8), %ymm0     /* B[i*n+j .. j+3] */
    vmulpd  (%r14,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %r12, %rax
    jle     .LvecB

.LtailB:
    cmpq    %r13, %rax
    jge     .LreduceB

.LscaB:
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  (%r14,%rax,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rax
    cmpq    %r13, %rax
    jl      .LscaB

.LreduceB:
    vhaddpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4      /* dot = B row . x */
    vmulsd  %xmm11, %xmm4, %xmm4     /* * beta */

    vmovsd  (%rcx,%r10,8), %xmm7     /* tmp[i] */
    vmulsd  %xmm10, %xmm7, %xmm7     /* * alpha */
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)      /* y[i] */

    incq    %r10
    leaq    (%r11,%r13,8), %r11      /* advance row base by n*8 bytes */
    cmpq    %r13, %r10
    jl      .LrowB

    vzeroupper
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
