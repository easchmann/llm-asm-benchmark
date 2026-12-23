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

    # Save arguments in callee-saved registers.
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = x
    movq    %r8,  %rbx              # rbx = y
    movq    %r9,  %rbp              # rbp = tmp

    movq    %r13, %r10
    andq    $-4, %r10               # r10 = q = n & ~3
    movq    %r13, %r11
    shlq    $3, %r11                # r11 = row stride = 8*n

    # Phase 1: tmp[i] = dot(A[i,*], x).
    movq    %r14, %rdx              # current A row
    xorl    %edi, %edi              # i = 0

.Lphase1_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # four-lane dot-product accumulator
    xorl    %esi, %esi              # j = 0

.Lphase1_vector:
    cmpq    %r10, %rsi
    jae     .Lphase1_reduce
    vmovupd (%rdx, %rsi, 8), %ymm1
    vmovupd (%r15, %rsi, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rsi
    jmp     .Lphase1_vector

.Lphase1_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # At this point j == q; handle the remaining zero to three elements.
.Lphase1_tail:
    cmpq    %r13, %rsi
    jae     .Lphase1_store
    vmovsd  (%rdx, %rsi, 8), %xmm1
    vmulsd  (%r15, %rsi, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .Lphase1_tail

.Lphase1_store:
    vmovsd  %xmm0, (%rbp, %rdi, 8)
    addq    %r11, %rdx
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lphase1_row

    # Phase 2: clear all of y, whose initial contents are undefined.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi

.Lclear_vector:
    cmpq    %r10, %rsi
    jae     .Lclear_tail
    vmovupd %ymm0, (%rbx, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lclear_vector

.Lclear_tail:
    cmpq    %r13, %rsi
    jae     .Lphase3_init
    vmovsd  %xmm0, (%rbx, %rsi, 8)
    incq    %rsi
    jmp     .Lclear_tail

    # Phase 3: for each row, y[j] += A[i,j] * tmp[i].
.Lphase3_init:
    movq    %r14, %rdx              # reset current A row
    xorl    %edi, %edi              # i = 0

.Lphase3_row:
    vbroadcastsd (%rbp, %rdi, 8), %ymm1
    xorl    %esi, %esi              # j = 0

.Lphase3_vector:
    cmpq    %r10, %rsi
    jae     .Lphase3_tail
    vmovupd (%rdx, %rsi, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rbx, %rsi, 8), %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lphase3_vector

.Lphase3_tail:
    cmpq    %r13, %rsi
    jae     .Lphase3_row_done
    vmovsd  (%rdx, %rsi, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rbx, %rsi, 8), %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %rsi, 8)
    incq    %rsi
    jmp     .Lphase3_tail

.Lphase3_row_done:
    addq    %r11, %rdx
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lphase3_row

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
