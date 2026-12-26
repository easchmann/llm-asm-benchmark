    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Persistent arguments and broadcast constants.
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    movq    16(%rbp), %r15          # w
    movq    24(%rbp), %r14          # x
    movq    32(%rbp), %rbx          # y

    vbroadcastsd %xmm0, %ymm15      # alpha
    vbroadcastsd %xmm1, %ymm14      # beta

    # r11 = 8*n, r10 = 8*(n & ~3).
    movq    %r12, %r11
    shlq    $3, %r11
    movq    %r12, %r10
    andq    $-4, %r10
    shlq    $3, %r10

    # Phase 1: A[i,j] = (A[i,j] + u1[i]*v1[j]) + u2[i]*v2[j].
    # rsi = current A row; rdx/u1 and r8/u2 advance by one element
    # per row; rcx/v1 and r9/v2 remain base pointers.
    movq    %r13, %rsi
    movq    %r12, %rdi

.Lphase1_row:
    vbroadcastsd (%rdx), %ymm12
    vbroadcastsd (%r8), %ymm13
    xorl    %eax, %eax              # byte offset within the row

.Lphase1_vector_test:
    cmpq    %r10, %rax
    jae     .Lphase1_scalar_test

    vmovupd (%rsi,%rax), %ymm0
    vmovupd (%rcx,%rax), %ymm1
    vmulpd  %ymm12, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rax), %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax)

    addq    $32, %rax
    jmp     .Lphase1_vector_test

.Lphase1_scalar_test:
    cmpq    %r11, %rax
    jae     .Lphase1_row_done

    vmovsd  (%rsi,%rax), %xmm0
    vmovsd  (%rcx,%rax), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%rax), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax)

    addq    $8, %rax
    jmp     .Lphase1_scalar_test

.Lphase1_row_done:
    addq    %r11, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rdi
    jne     .Lphase1_row

    # Phase 2: x[i] += (beta*A[j,i])*y[j].
    # Four adjacent i values are accumulated together while j increases.
    xorl    %eax, %eax

.Lphase2_vector_test:
    cmpq    %r10, %rax
    jae     .Lphase2_scalar_test

    vmovupd (%r14,%rax), %ymm8      # initial x values / accumulators
    leaq    (%r13,%rax), %rsi       # &A[0,i]
    movq    %rbx, %rdx              # current y element
    movq    %r12, %rcx              # j countdown

.Lphase2_vector_inner:
    vmovupd (%rsi), %ymm0
    vbroadcastsd (%rdx), %ymm1
    vmulpd  %ymm14, %ymm0, %ymm0    # beta*A
    vmulpd  %ymm1, %ymm0, %ymm0     # (beta*A)*y[j]
    vaddpd  %ymm0, %ymm8, %ymm8

    addq    %r11, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lphase2_vector_inner

    vmovupd %ymm8, (%r14,%rax)
    addq    $32, %rax
    jmp     .Lphase2_vector_test

.Lphase2_scalar_test:
    cmpq    %r11, %rax
    jae     .Lphase2_done

    vmovsd  (%r14,%rax), %xmm8
    leaq    (%r13,%rax), %rsi
    movq    %rbx, %rdx
    movq    %r12, %rcx

.Lphase2_scalar_inner:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8

    addq    %r11, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lphase2_scalar_inner

    vmovsd  %xmm8, (%r14,%rax)
    addq    $8, %rax
    jmp     .Lphase2_scalar_test

.Lphase2_done:
    # Phase 3: x[i] += z[i].
    movq    40(%rbp), %rdx          # z
    xorl    %eax, %eax

.Lphase3_vector_test:
    cmpq    %r10, %rax
    jae     .Lphase3_scalar_test

    vmovupd (%r14,%rax), %ymm0
    vmovupd (%rdx,%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)

    addq    $32, %rax
    jmp     .Lphase3_vector_test

.Lphase3_scalar_test:
    cmpq    %r11, %rax
    jae     .Lphase3_done

    vmovsd  (%r14,%rax), %xmm0
    vmovsd  (%rdx,%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax)

    addq    $8, %rax
    jmp     .Lphase3_scalar_test

.Lphase3_done:
    # Phase 4: w[i] += (alpha*A[i,j])*x[j].
    # Keep each reduction scalar so contributions are added in j order.
    movq    %r13, %rsi              # current A row
    movq    %r15, %rdi              # current w element
    movq    %r12, %r8               # row countdown

.Lphase4_row:
    vmovsd  (%rdi), %xmm8
    xorl    %eax, %eax

.Lphase4_inner_test:
    cmpq    %r11, %rax
    jae     .Lphase4_row_done

    vmovsd  (%rsi,%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # alpha*A
    vmovsd  (%r14,%rax), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0     # (alpha*A)*x[j]
    vaddsd  %xmm0, %xmm8, %xmm8

    addq    $8, %rax
    jmp     .Lphase4_inner_test

.Lphase4_row_done:
    vmovsd  %xmm8, (%rdi)
    addq    %r11, %rsi
    addq    $8, %rdi
    decq    %r8
    jne     .Lphase4_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
