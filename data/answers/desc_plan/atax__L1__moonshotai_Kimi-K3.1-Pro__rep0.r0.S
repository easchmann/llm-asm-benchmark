    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = current A row
    movq    %rcx, %r15          # r15 = x
    movq    %r8,  %rbx          # rbx = y
    movq    %r9,  %rbp          # rbp = tmp

    movq    %rsi, %r11
    shlq    $3, %r11            # r11 = B = 8*n
    movq    %r11, %rsi
    andq    $-32, %rsi          # rsi = V = 32*floor(n/4)

    # Initialize all elements of y to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lzero_vector:
    cmpq    %rsi, %rax
    jae     .Lzero_scalar
    vmovupd %ymm0, (%rbx,%rax)
    addq    $32, %rax
    jmp     .Lzero_vector

.Lzero_scalar:
    cmpq    %r11, %rax
    jae     .Lrows_init
    vmovsd  %xmm0, (%rbx,%rax)
    addq    $8, %rax
    jmp     .Lzero_scalar

.Lrows_init:
    xorl    %r10d, %r10d        # r10 = i

.Lrow_loop:
    # Compute tmp[i] = sum_j A[i][j] * x[j].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Ldot_vector:
    cmpq    %rsi, %rax
    jae     .Ldot_reduce
    vmovupd (%r14,%rax), %ymm1
    vmovupd (%r15,%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %r11, %rax
    jae     .Ldot_done
    vmovsd  (%r14,%rax), %xmm2
    vmulsd  (%r15,%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    jmp     .Ldot_scalar

.Ldot_done:
    vmovsd  %xmm0, (%rbp,%r10,8)

    # Broadcast tmp[i] for vector updates; xmm0 retains its scalar copy.
    vbroadcastsd (%rbp,%r10,8), %ymm1
    xorl    %eax, %eax

    # y[j] += A[i][j] * tmp[i].
.Lupdate_vector:
    cmpq    %rsi, %rax
    jae     .Lupdate_scalar
    vmovupd (%r14,%rax), %ymm2
    vmovupd (%rbx,%rax), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax)
    addq    $32, %rax
    jmp     .Lupdate_vector

.Lupdate_scalar:
    cmpq    %r11, %rax
    jae     .Lrow_done
    vmovsd  (%r14,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rbx,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rax)
    addq    $8, %rax
    jmp     .Lupdate_scalar

.Lrow_done:
    addq    %r11, %r14
    incq    %r10
    cmpq    %r12, %r10
    jl      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
