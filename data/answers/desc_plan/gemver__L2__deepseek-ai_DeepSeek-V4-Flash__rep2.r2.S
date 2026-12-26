    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    # rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # stack: 8(rsp)=w, 16(rsp)=x, 24(rsp)=y, 32(rsp)=z
    movq    8(%rsp), %r14           # w
    movq    16(%rsp), %r15          # x
    movq    24(%rsp), %r10          # y
    movq    32(%rsp), %r11          # z

    # Save alpha and beta
    vmovsd  %xmm0, %xmm8
    vmovsd  %xmm1, %xmm9

    # Compute row stride bytes = n * 8
    movq    %r12, %rax
    shlq    $3, %rax                # rax = n*8
    movq    %rax, %rbp              # rbp = row_stride

    # ------------------------------------------------------------
    # Phase 1: A = A + u1 * v1^T + u2 * v2^T
    # ------------------------------------------------------------
    xorl    %ebx, %ebx              # i = 0
.Lp1_outer:
    cmpq    %r12, %rbx
    jge     .Lp1_done

    # load u1[i] and u2[i]
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%rdx,%rax), %xmm0      # u1[i]
    vmovsd  (%r8,%rax), %xmm1       # u2[i]

    # broadcast
    vbroadcastsd %xmm0, %ymm2       # v_u1i
    vbroadcastsd %xmm1, %ymm3       # v_u2i

    # inner loop over columns
    xorl    %ebp, %ebp              # j = 0
    movq    %r13, %rsi              # row_ptr = A + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %rax, %rsi

    # vector loop j + 4 <= n
    movq    %r12, %rax
    andq    $-4, %rax               # n & ~3
    cmpq    %rax, %rbp
    jge     .Lp1_remain

.Lp1_vec_loop:
    # load v1[j..j+3], v2[j..j+3]
    movq    %rbp, %rax
    shlq    $3, %rax
    vmovupd (%rcx,%rax), %ymm4      # v1[j..j+3]
    vmovupd (%r9,%rax), %ymm5       # v2[j..j+3]

    # load A[i*n+j .. j+3]
    vmovupd (%rsi,%rbp,8), %ymm6

    # compute A += u1i*v1 + u2i*v2
    vmulpd  %ymm2, %ymm4, %ymm7
    vmulpd  %ymm3, %ymm5, %ymm8
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm8, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rbp,8)

    addq    $4, %rbp
    cmpq    %rax, %rbp
    jl      .Lp1_vec_loop

.Lp1_remain:
    # scalar remainder
.Lp1_rem_loop:
    cmpq    %r12, %rbp
    jge     .Lp1_next_row

    # compute index i*n + j
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbp, %rax
    shlq    $3, %rax

    # load A element
    vmovsd  (%r13,%rax), %xmm6
    # load v1[j], v2[j]
    movq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  (%rcx,%rsi), %xmm7
    vmovsd  (%r9,%rsi), %xmm8

    # compute u1i*v1[j] + u2i*v2[j]
    vmovsd  %xmm0, %xmm10
    vmovsd  %xmm1, %xmm11
    vmulsd  %xmm7, %xmm10, %xmm7
    vmulsd  %xmm8, %xmm11, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rax)

    incq    %rbp
    jmp     .Lp1_rem_loop

.Lp1_next_row:
    incq    %rbx
    jmp     .Lp1_outer

.Lp1_done:

    # ------------------------------------------------------------
    # Phase 2: x = x + beta * A^T * y + z
    # ------------------------------------------------------------
    xorl    %ebx, %ebx              # j_block = 0

.Lp2_colblock:
    cmpq    %r12, %rbx
    jge     .Lp2_done

    # if j+4 > n go scalar
    leaq    4(%rbx), %rax
    cmpq    %r12, %rax
    ja      .Lp2_scalar_rem

    # init acc = 0
    vxorpd  %ymm6, %ymm6, %ymm6

    # row loop i = 0 .. n-1
    xorl    %ebp, %ebp
.Lp2_row_loop:
    cmpq    %r12, %rbp
    jge     .Lp2_row_done

    # load y[i] and broadcast
    movq    %rbp, %rax
    shlq    $3, %rax
    vmovsd  (%r10,%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # load A[i*n + j_block .. j_block+3]
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    shlq    $3, %rax
    vmovupd (%r13,%rax), %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm6

    incq    %rbp
    jmp     .Lp2_row_loop

.Lp2_row_done:
    # x[j..j+3] = x + beta*acc + z
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovupd (%r15,%rax), %ymm2
    vbroadcastsd %xmm9, %ymm3
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd (%r11,%rax), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax)

    addq    $4, %rbx
    jmp     .Lp2_colblock

.Lp2_scalar_rem:
    # scalar column-by-column
    cmpq    %r12, %rbx
    jge     .Lp2_done

    vxorpd  %xmm6, %xmm6, %xmm6
    xorl    %ebp, %ebp
.Lp2_scalar_row:
    cmpq    %r12, %rbp
    jge     .Lp2_scalar_done

    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r13,%rax), %xmm0
    movq    %rbp, %rax
    shlq    $3, %rax
    vmovsd  (%r10,%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6

    incq    %rbp
    jmp     .Lp2_scalar_row

.Lp2_scalar_done:
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r15,%rax), %xmm0
    vmovsd  %xmm9, %xmm1
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  (%r11,%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax)

    incq    %rbx
    jmp     .Lp2_scalar_rem

.Lp2_done:

    # ------------------------------------------------------------
    # Phase 3: w = w + alpha * A * x
    # ------------------------------------------------------------
    xorl    %ebx, %ebx              # i = 0

.Lp3_outer:
    cmpq    %r12, %rbx
    jge     .Lp3_done

    # row_ptr = A + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %rsi

    vxorpd  %ymm6, %ymm6, %ymm6

    # vector loop n & ~3
    xorl    %ebp, %ebp
    movq    %r12, %rax
    andq    $-4, %rax
.Lp3_vec_loop:
    cmpq    %rax, %rbp
    jge     .Lp3_scalar_rem

    vmovupd (%rsi,%rbp,8), %ymm0
    vmovupd (%r15,%rbp,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6

    addq    $4, %rbp
    jmp     .Lp3_vec_loop

.Lp3_scalar_rem:
    # horizontal sum
    vhaddpd %ymm6, %ymm6, %ymm6
    vhaddpd %ymm6, %ymm6, %ymm6
    vmovddup %xmm6, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6

    cmpq    %r12, %rbp
    jge     .Lp3_scalar_done
.Lp3_scalar_loop:
    vmovsd  (%rsi,%rbp,8), %xmm0
    vmovsd  (%r15,%rbp,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Lp3_scalar_loop

.Lp3_scalar_done:
    vmovsd  %xmm8, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r14,%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax)

    incq    %rbx
    jmp     .Lp3_outer

.Lp3_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
