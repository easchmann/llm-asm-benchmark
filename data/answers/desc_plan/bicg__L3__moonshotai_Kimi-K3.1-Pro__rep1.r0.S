.text
.globl bicg
.type bicg, @function
bicg:
    /* Load the stack argument before changing the stack pointer. */
    movq    8(%rsp), %r11           /* r */

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* m */
    movq    %rsi, %r13              /* rows remaining = n */
    movq    %rdx, %r14              /* current A row */
    movq    %rcx, %r15              /* s */
    movq    %r8, %rbx               /* current q element */

    leaq    0(,%rdi,8), %r10        /* row_bytes = 8*m */
    movq    %r10, %rdx
    andq    $-32, %rdx              /* vec_bytes = 32*floor(m/4) */

    /* Clear all m elements of s. */
    xorl    %esi, %esi              /* byte offset */
    vxorpd  %ymm0, %ymm0, %ymm0

.Lclear_vectors:
    cmpq    %rdx, %rsi
    jae     .Lclear_scalars
    vmovups %ymm0, (%r15,%rsi)
    addq    $32, %rsi
    jmp     .Lclear_vectors

.Lclear_scalars:
    cmpq    %r10, %rsi
    jae     .Lrow_loop
    vmovsd  %xmm0, (%r15,%rsi)
    addq    $8, %rsi
    jmp     .Lclear_scalars

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector q accumulator */
    vbroadcastsd (%r11), %ymm3      /* r[i] */
    xorl    %esi, %esi

.Lrow_vectors:
    cmpq    %rdx, %rsi
    jae     .Lreduce_q

    vmovups (%r14,%rsi), %ymm1      /* four A elements */
    vmovups (%r9,%rsi), %ymm2       /* four p elements */
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm3, %ymm1, %ymm1     /* A elements times r[i] */
    vmovups (%r15,%rsi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r15,%rsi)

    addq    $32, %rsi
    jmp     .Lrow_vectors

.Lreduce_q:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrow_scalars:
    cmpq    %r10, %rsi
    jae     .Lrow_done

    vmovsd  (%r14,%rsi), %xmm1      /* A[i*m+j] */
    vmulsd  (%r9,%rsi), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r15,%rsi), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rsi)

    addq    $8, %rsi
    jmp     .Lrow_scalars

.Lrow_done:
    vmovsd  %xmm0, (%rbx)
    addq    %r10, %r14
    addq    $8, %rbx
    addq    $8, %r11
    decq    %r13
    jne     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
