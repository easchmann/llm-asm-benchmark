.text
.globl mvt
.type mvt,@function
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    pushq   %rbx
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Lret

    # ---------------------------------------------------------------
    # First loop: x1[i] += sum_j A[i*n+j]*y_1[j]
    # ---------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Lsecond_init

    # row_ptr = A + i*n*8
    movq    %r10, %rax
    imulq   %rdi, %rax            # i*n
    leaq    (%r9,%rax,8), %r11    # row_ptr

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator

    movq    %rdi, %r12
    subq    $4, %r12              # limit = n-4
    xorq    %rbx, %rbx            # j = 0

.Lrow_vec:
    cmpq    %r12, %rbx
    jg      .Lrow_tail

    vmovupd (%r11,%rbx,8), %ymm1  # A[i*n+j .. j+3]
    vmovupd (%rcx,%rbx,8), %ymm2  # y_1[j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rbx
    jmp     .Lrow_vec

.Lrow_tail:
    # horizontal reduce ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lrow_scalar:
    cmpq    %rdi, %rbx
    jge     .Lrow_store

    vmovsd  (%r11,%rbx,8), %xmm1
    vmovsd  (%rcx,%rbx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rbx
    jmp     .Lrow_scalar

.Lrow_store:
    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

    # ---------------------------------------------------------------
    # Second loop (reordered): for j: for i: x2[i] += A[j*n+i]*y_2[j]
    # (mathematically identical to for i: for j: x2[i]+=A[j*n+i]*y_2[j])
    # ---------------------------------------------------------------
.Lsecond_init:
    xorq    %r10, %r10            # j = 0
.Lcol_loop:
    cmpq    %rdi, %r10
    jge     .Lret

    vmovsd  (%r8,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm4     # broadcast y_2[j]

    movq    %r10, %rax
    imulq   %rdi, %rax            # j*n
    leaq    (%r9,%rax,8), %r11    # row_ptr = A + j*n*8

    movq    %rdi, %r12
    subq    $4, %r12              # limit = n-4
    xorq    %rbx, %rbx            # i = 0

.Lcol_vec:
    cmpq    %r12, %rbx
    jg      .Lcol_tail

    vmovupd (%r11,%rbx,8), %ymm1  # A[j*n+i .. i+3]
    vmovupd (%rdx,%rbx,8), %ymm2  # x2[i .. i+3]
    vmulpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rbx,8)

    addq    $4, %rbx
    jmp     .Lcol_vec

.Lcol_tail:
    cmpq    %rdi, %rbx
    jge     .Lcol_next

    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%rdx,%rbx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rbx,8)

    incq    %rbx
    jmp     .Lcol_tail

.Lcol_next:
    incq    %r10
    jmp     .Lcol_loop

.Lret:
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
