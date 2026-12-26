    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A base
    movq    %rdx, %r14          # B base
    movq    %rcx, %r15          # tmp base
    # keep r8 = x, r9 = y

    # Save alpha and beta in xmm6, xmm7 (callee-saved)
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    # ------------------- First pass: tmp[i] = A_i * x -------------------
    xorl    %r11d, %r11d        # i = 0
.L0:
    cmpq    %r12, %r11
    jge     .L1

    # row offset = i*n*8
    movq    %r11, %rax
    imulq   %r12, %rax
    shlq    $3, %rax

    leaq    (%r13,%rax), %rsi   # A_row
    leaq    (%r15,%r11,8), %rcx # &tmp[i]

    vxorpd  %ymm0, %ymm0, %ymm0    # vector acc
    xorpd   %xmm4, %xmm4           # scalar acc

    xorl    %r10d, %r10d           # j = 0

.L2: # vector loop
    leaq    4(%r10), %rax
    cmpq    %r12, %rax
    jg      .L3

    vmovupd (%rsi,%r10,8), %ymm1
    vmovupd (%r8,%r10,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %r10
    jmp     .L2

.L3: # scalar remainder
    cmpq    %r12, %r10
    jge     .L4

.Ls1:
    movsd   (%rsi,%r10,8), %xmm1
    mulsd   (%r8,%r10,8), %xmm1
    addsd   %xmm1, %xmm4
    incq    %r10
    cmpq    %r12, %r10
    jl      .Ls1

.L4: # reduce vector acc
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm0, %xmm1, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0
    # now xmm0 has the horizontal sum in both lanes (duplicated)
    movsd   %xmm0, %xmm1        # move low double to xmm1
    addsd   %xmm4, %xmm1        # add scalar remainder
    movsd   %xmm1, (%rcx)

    incq    %r11
    jmp     .L0

.L1:
    # ------------------- Second pass: y[i] = alpha*tmp[i] + beta*(B_i*x) -------------------
    xorl    %r11d, %r11d

.L5:
    cmpq    %r12, %r11
    jge     .L6

    movq    %r11, %rax
    imulq   %r12, %rax
    shlq    $3, %rax

    leaq    (%r14,%rax), %rdx   # B_row

    vxorpd  %ymm0, %ymm0, %ymm0
    xorpd   %xmm4, %xmm4

    xorl    %r10d, %r10d

.L7:
    leaq    4(%r10), %rax
    cmpq    %r12, %rax
    jg      .L8

    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%r8,%r10,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %r10
    jmp     .L7

.L8:
    cmpq    %r12, %r10
    jge     .L9

.Ls2:
    movsd   (%rdx,%r10,8), %xmm1
    mulsd   (%r8,%r10,8), %xmm1
    addsd   %xmm1, %xmm4
    incq    %r10
    cmpq    %r12, %r10
    jl      .Ls2

.L9:
    # reduce vector acc
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm0, %xmm1, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, %xmm3        # move low double to xmm3
    addsd   %xmm4, %xmm3        # B_dot_x

    # load tmp[i]
    movsd   (%r15,%r11,8), %xmm4

    # compute y[i]
    mulsd   %xmm6, %xmm4        # alpha * tmp[i]
    mulsd   %xmm7, %xmm3        # beta * B_dot_x
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r9,%r11,8)

    incq    %r11
    jmp     .L5

.L6:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size gesummv, .-gesummv
