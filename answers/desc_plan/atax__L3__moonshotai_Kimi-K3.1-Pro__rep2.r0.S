    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve arguments in callee-saved registers.
    movq    %rdi, %rbp              # rbp = m
    movq    %rsi, %rbx              # rbx = n
    movq    %rdx, %r12              # r12 = A
    movq    %rcx, %r13              # r13 = x
    movq    %r8,  %r14              # r14 = y
    movq    %r9,  %r15              # r15 = tmp

    leaq    (,%rbx,8), %rdi         # rdi = row stride in bytes (8*n)
    movq    %rbx, %rdx
    andq    $-4, %rdx               # rdx = q = n rounded down to multiple of 4

    # First pass: tmp[i] = dot(A[i,*], x).
    movq    %r12, %r8               # current A row
    movq    %r15, %r9               # current tmp element
    movq    %rbp, %r10              # remaining rows

.Ldot_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xorl    %esi, %esi              # j = 0

.Ldot_vector:
    cmpq    %rdx, %rsi
    jae     .Ldot_reduce

    vmovupd (%r8,%rsi,8), %ymm1
    vmovupd (%r13,%rsi,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rsi
    jmp     .Ldot_vector

.Ldot_reduce:
    # Reduce four vector lanes to one scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rbx, %rsi
    jae     .Ldot_store

    vmovsd  (%r8,%rsi,8), %xmm1
    vmulsd  (%r13,%rsi,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rsi
    jmp     .Ldot_scalar

.Ldot_store:
    vmovsd  %xmm0, (%r9)
    addq    %rdi, %r8               # next A row
    addq    $8, %r9                 # next tmp element
    decq    %r10
    jne     .Ldot_row

    # Clear y before accumulating into it.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi

.Lclear_vector:
    cmpq    %rdx, %rsi
    jae     .Lclear_scalar

    vmovupd %ymm0, (%r14,%rsi,8)
    addq    $4, %rsi
    jmp     .Lclear_vector

.Lclear_scalar:
    cmpq    %rbx, %rsi
    jae     .Lsecond_init

    vmovsd  %xmm0, (%r14,%rsi,8)
    incq    %rsi
    jmp     .Lclear_scalar

    # Second pass: y[j] += A[i,j] * tmp[i].
.Lsecond_init:
    movq    %r12, %r8               # reset to first A row
    movq    %r15, %r9               # reset to tmp[0]
    movq    %rbp, %r10              # remaining rows

.Loutput_row:
    vbroadcastsd (%r9), %ymm3       # ymm3 = {tmp[i], tmp[i], tmp[i], tmp[i]}
    xorl    %esi, %esi              # j = 0

.Loutput_vector:
    cmpq    %rdx, %rsi
    jae     .Loutput_scalar

    vmovupd (%r8,%rsi,8), %ymm1
    vmovupd (%r14,%rsi,8), %ymm2
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rsi,8)

    addq    $4, %rsi
    jmp     .Loutput_vector

.Loutput_scalar:
    cmpq    %rbx, %rsi
    jae     .Loutput_row_done

    vmovsd  (%r8,%rsi,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r14,%rsi,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rsi,8)

    incq    %rsi
    jmp     .Loutput_scalar

.Loutput_row_done:
    addq    %rdi, %r8               # next A row
    addq    $8, %r9                 # next tmp element
    decq    %r10
    jne     .Loutput_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
