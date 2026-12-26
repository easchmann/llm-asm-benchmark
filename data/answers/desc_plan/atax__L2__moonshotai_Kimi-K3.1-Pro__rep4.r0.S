    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */
    movq    %rdx, %r14              /* r14 = A base */
    movq    %rcx, %r15              /* r15 = x */
                                    /* r8 = y, r9 = tmp */

    movq    %r13, %rbx
    andq    $-4, %rbx               /* rbx = n rounded down to multiple of 4 */

    movq    %r13, %rdi
    shlq    $3, %rdi                /* rdi = row stride in bytes */

    /* Phase 1: tmp[i] = dot(A[i,*], x). */
    movq    %r14, %r10
    xorl    %r11d, %r11d

.Ldot_row:
    xorl    %eax, %eax              /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

.Ldot_vector:
    cmpq    %rbx, %rax
    jae     .Ldot_reduce

    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %r13, %rax
    jae     .Ldot_store

    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Ldot_scalar

.Ldot_store:
    vmovsd  %xmm0, (%r9,%r11,8)
    addq    %rdi, %r10
    incq    %r11
    cmpq    %r12, %r11
    jb      .Ldot_row

    /* Phase 2: y[0..n-1] = 0. */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0

.Lzero_vector:
    cmpq    %rbx, %rax
    jae     .Lzero_scalar

    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vector

.Lzero_scalar:
    cmpq    %r13, %rax
    jae     .Laccumulate_setup

    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar

    /* Phase 3: y[j] += A[i,j] * tmp[i]. */
.Laccumulate_setup:
    movq    %r14, %r10
    xorl    %r11d, %r11d

.Laccumulate_row:
    vbroadcastsd (%r9,%r11,8), %ymm3
    xorl    %eax, %eax

.Laccumulate_vector:
    cmpq    %rbx, %rax
    jae     .Laccumulate_scalar

    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)

    addq    $4, %rax
    jmp     .Laccumulate_vector

.Laccumulate_scalar:
    cmpq    %r13, %rax
    jae     .Laccumulate_next_row

    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)

    incq    %rax
    jmp     .Laccumulate_scalar

.Laccumulate_next_row:
    addq    %rdi, %r10
    incq    %r11
    cmpq    %r12, %r11
    jb      .Laccumulate_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
