    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r11          # r11 = A
    movq    %rdx, %r12          # r12 = B
    movq    %rcx, %r13          # r13 = tmp
    movq    %r8, %r14           # r14 = x
    movq    %r9, %r15           # r15 = y

    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    # Test small n — just use scalar path for n <= 1
    cmpq    $1, %r10
    jle     .Lscalar

    # ---- compute tmp = alpha * A * x ----
    xorl    %r8d, %r8d          # i = 0
.Lloop_i:
    cmpq    %r10, %r8
    jge     .Lcompute_y

    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0

    xorl    %r9d, %r9d          # j = 0
    movq    %r8, %rax
    imulq   %r10, %rax          # i*n

.Lloop_j:
    cmpq    %r10, %r9
    jge     .Lstore_tmp

    movq    %r10, %rdx
    subq    %r9, %rdx
    cmpq    $4, %rdx
    jl      .Lscalar_remainder

    # vector 4-wide
    vmovupd (%r11,%rax,8), %ymm1
    vmovupd (%r14,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r9
    addq    $4, %rax
    jmp     .Lloop_j

.Lscalar_remainder:
    movsd   (%r11,%rax,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    incq    %rax
    jmp     .Lloop_j

.Lstore_tmp:
    vbroadcastsd %xmm6, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)
    incq    %r8
    jmp     .Lloop_i

.Lcompute_y:
    # ---- y = beta * B * x + tmp ----
    xorl    %r8d, %r8d
.Ly_loop_i:
    cmpq    %r10, %r8
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %r9d, %r9d
    movq    %r8, %rax
    imulq   %r10, %rax

.Ly_loop_j:
    cmpq    %r10, %r9
    jge     .Lstore_y

    movq    %r10, %rdx
    subq    %r9, %rdx
    cmpq    $4, %rdx
    jl      .Ly_scalar_remainder

    vmovupd (%r12,%rax,8), %ymm1
    vmovupd (%r14,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r9
    addq    $4, %rax
    jmp     .Ly_loop_j

.Ly_scalar_remainder:
    movsd   (%r12,%rax,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    incq    %rax
    jmp     .Ly_loop_j

.Lstore_y:
    vbroadcastsd %xmm7, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%r13,%r8,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r8,8)
    incq    %r8
    jmp     .Ly_loop_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lscalar:
    # n <=1 — fully scalar
    xorl    %r8d, %r8d
.Lscalar_i:
    cmpq    %r10, %r8
    jge     .Ldone

    xorpd   %xmm0, %xmm0
    xorl    %r9d, %r9d
    movq    %r8, %rax
    imulq   %r10, %rax

.Lscalar_j:
    cmpq    %r10, %r9
    jge     .Lscalar_store_tmp

    movsd   (%r11,%rax,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    incq    %rax
    jmp     .Lscalar_j

.Lscalar_store_tmp:
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r13,%r8,8)

    # also do y row directly (n=1 so trivial)
    xorpd   %xmm0, %xmm0
    xorl    %r9d, %r9d
    movq    %r8, %rax
    imulq   %r10, %rax

.Lscalar_y_j:
    cmpq    %r10, %r9
    jge     .Lscalar_store_y

    movsd   (%r12,%rax,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    incq    %rax
    jmp     .Lscalar_y_j

.Lscalar_store_y:
    mulsd   %xmm7, %xmm0
    addsd   (%r13,%r8,8), %xmm0
    movsd   %xmm0, (%r15,%r8,8)

    incq    %r8
    jmp     .Lscalar_i

    .size gesummv, .-gesummv
