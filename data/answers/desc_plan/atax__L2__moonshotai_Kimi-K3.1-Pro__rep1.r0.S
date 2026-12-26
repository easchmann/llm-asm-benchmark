    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* m */
    movq    %rsi, %r13              /* n */
    movq    %rdx, %r14              /* A */
    movq    %rcx, %r15              /* x */
    movq    %r8,  %rbx              /* y */
    movq    %r9,  %rbp              /* tmp */

    leaq    (,%r13,8), %r10         /* row stride in bytes */
    movq    %r13, %r11
    andq    $-4, %r11               /* n rounded down to a multiple of 4 */

    /* tmp[i] = dot(A[i,*], x) */
    movq    %r14, %r9
    xorl    %r8d, %r8d
.Ldot_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx

    cmpq    %r11, %rcx
    jge     .Ldot_reduce
.Ldot_vector:
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .Ldot_vector

.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_tail_test:
    cmpq    %r13, %rcx
    jge     .Ldot_store
    vmovsd  (%r9,%rcx,8), %xmm1
    vmulsd  (%r15,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ldot_tail_test

.Ldot_store:
    vmovsd  %xmm0, (%rbp,%r8,8)
    addq    %r10, %r9
    incq    %r8
    cmpq    %r12, %r8
    jl      .Ldot_row

    /* Initialize all of y to zero. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx
    cmpq    %r11, %rcx
    jge     .Lzero_tail_test
.Lzero_vector:
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .Lzero_vector

.Lzero_tail_test:
    cmpq    %r13, %rcx
    jge     .Lzero_done
    vmovsd  %xmm0, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Lzero_tail_test

    /* y[j] += A[i,j] * tmp[i] for every row i. */
.Lzero_done:
    movq    %r14, %r9
    xorl    %r8d, %r8d
.Laccum_row:
    vbroadcastsd (%rbp,%r8,8), %ymm3
    xorl    %ecx, %ecx

    cmpq    %r11, %rcx
    jge     .Laccum_tail_test
.Laccum_vector:
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .Laccum_vector

.Laccum_tail_test:
    cmpq    %r13, %rcx
    jge     .Laccum_next_row
    vmovsd  (%r9,%rcx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rbx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Laccum_tail_test

.Laccum_next_row:
    addq    %r10, %r9
    incq    %r8
    cmpq    %r12, %r8
    jl      .Laccum_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
