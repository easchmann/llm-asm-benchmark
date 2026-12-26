    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # load args from stack (after 5 pushes + 8 sub = 48 bytes offset)
    movq    48(%rsp), %r10    # w
    movq    56(%rsp), %r11    # x
    movq    64(%rsp), %rbx    # y
    movq    72(%rsp), %r12    # z

    # save alpha and beta
    vmovapd %xmm0, %xmm14     # alpha
    vmovapd %xmm1, %xmm15     # beta

    # r15 = n & -4 for vector loop count
    movq    %rdi, %r15
    andq    $-4, %r15

    # ---------- Step 1: A = A + u1*v1^T + u2*v2^T ----------
    xorq    %r14, %r14        # row = 0
.Lrow_loop_A:
    cmpq    %rdi, %r14
    jge     .Ldone_A
    # load u1[i], u2[i]
    movq    %r14, %rax
    shlq    $3, %rax          # i*8
    vbroadcastsd (%rdx,%rax), %ymm2   # u1[i]
    vbroadcastsd (%r8,%rax), %ymm3    # u2[i]
    # r13 = &A[i][0]
    movq    %r14, %r13
    imulq   %rdi, %r13
    shlq    $3, %r13
    addq    %rsi, %r13

    # vector part for j = 0 .. n-4
    xorq    %rax, %rax
.Lcol_loop_A:
    cmpq    %r15, %rax
    jge     .Ltail_A
    vmovupd (%rcx,%rax,8), %ymm4   # v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5    # v2[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd (%r13,%rax,8), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lcol_loop_A
.Ltail_A:
    cmpq    %rdi, %rax
    jge     .Lnext_row_A
.Ltail_A_scalar:
    movsd   (%rcx,%rax,8), %xmm4
    movsd   (%r9,%rax,8), %xmm5
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   (%r13,%rax,8), %xmm4
    movsd   %xmm4, (%r13,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_A_scalar
.Lnext_row_A:
    incq    %r14
    jmp     .Lrow_loop_A
.Ldone_A:

    # ---------- Step 2: x += beta * A^T y ----------
    xorq    %r14, %r14        # row = 0
.Lrow_loop_x:
    cmpq    %rdi, %r14
    jge     .Ldone_x
    # t = beta * y[row]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rbx,%rax), %xmm13
    mulsd   %xmm15, %xmm13
    vbroadcastsd %xmm13, %ymm2
    # r13 = &A[row][0]
    movq    %r14, %r13
    imulq   %rdi, %r13
    shlq    $3, %r13
    addq    %rsi, %r13

    # vector cols
    xorq    %rax, %rax
.Lcol_loop_x:
    cmpq    %r15, %rax
    jge     .Ltail_x
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lcol_loop_x
.Ltail_x:
    cmpq    %rdi, %rax
    jge     .Lnext_row_x
.Ltail_x_scalar:
    movsd   (%r13,%rax,8), %xmm3
    mulsd   %xmm13, %xmm3
    addsd   (%r11,%rax,8), %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_x_scalar
.Lnext_row_x:
    incq    %r14
    jmp     .Lrow_loop_x
.Ldone_x:

    # ---------- Step 3: x += z ----------
    xorq    %rax, %rax
.Lloop_z:
    cmpq    %r15, %rax
    jge     .Ltail_z
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lloop_z
.Ltail_z:
    cmpq    %rdi, %rax
    jge     .Ldone_z
    movsd   (%r11,%rax,8), %xmm0
    movsd   (%r12,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .Ltail_z
.Ldone_z:

    # ---------- Step 4: w += alpha * A x ----------
    xorq    %r14, %r14        # row = 0
.Lrow_loop_w:
    cmpq    %rdi, %r14
    jge     .Ldone_w
    # r13 = &A[row][0]
    movq    %r14, %r13
    imulq   %rdi, %r13
    shlq    $3, %r13
    addq    %rsi, %r13

    # dot product
    vxorps  %ymm6, %ymm6, %ymm6
    xorq    %rax, %rax
.Lcol_loop_w:
    cmpq    %r15, %rax
    jge     .Ltail_w
    vmovupd (%r13,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    addq    $4, %rax
    jmp     .Lcol_loop_w
.Ltail_w:
    # reduce ymm6 to scalar
    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    # xmm6[0] now contains the sum
    # scalar tail
    cmpq    %rdi, %rax
    jge     .Ldone_tail_w
.Ltail_w_scalar:
    movsd   (%r13,%rax,8), %xmm0
    mulsd   (%r11,%rax,8), %xmm0
    addsd   %xmm0, %xmm6
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_w_scalar
.Ldone_tail_w:
    # w[i] += alpha * dot
    movsd   %xmm6, %xmm0
    mulsd   %xmm14, %xmm0
    movq    %r14, %rax
    shlq    $3, %rax
    addsd   (%r10,%rax), %xmm0
    movsd   %xmm0, (%r10,%rax)
    incq    %r14
    jmp     .Lrow_loop_w
.Ldone_w:

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
