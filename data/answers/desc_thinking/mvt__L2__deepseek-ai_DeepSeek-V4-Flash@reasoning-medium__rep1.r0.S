    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved / registers we control
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # x1
    movq    %rdx, %r14          # x2
    movq    %rcx, %r15          # y_1
    movq    %r8,  %rbx          # y_2
    movq    %r9,  %rbp          # A

    xorl    %r11d, %r11d        # j = 0

.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    # row_ptr = A + j*n
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%rbp,%rax,8), %r8  # r8 = row_ptr

    # scalar y2_j = y2[j]
    vmovsd  (%rbx,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm1    # ymm1 = (y2_j, y2_j, y2_j, y2_j)

    # accumulator for dot product (vector) = 0
    vxorpd  %ymm2, %ymm2, %ymm2

    xorl    %r9d, %r9d          # i = 0

    # Vector loop: process 4 doubles at a time
.Linner_vecloop:
    leaq    -4(%r12), %rax
    cmpq    %rax, %r9
    jg      .Linner_tail

    movq    %r9, %rcx
    shlq    $3, %rcx            # i * 8

    vmovupd (%r8,%rcx), %ymm3   # A_val
    vmovupd (%r15,%rcx), %ymm4  # y1_val
    vmovupd (%r14,%rcx), %ymm5  # x2_val

    # dot: acc += A_val * y1_val
    vmulpd  %ymm4, %ymm3, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    # x2 += A_val * y2_j
    vmulpd  %ymm1, %ymm3, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rcx)

    addq    $4, %r9
    jmp     .Linner_vecloop

.Linner_tail:
    # scalar accumulator for the tail (since vector lanes may not match i % 4)
    vxorpd  %xmm7, %xmm7, %xmm7

    cmpq    %r12, %r9
    jge     .Linner_end

.Ltail_loop:
    movq    %r9, %rcx
    shlq    $3, %rcx

    vmovsd  (%r8,%rcx), %xmm3   # A_val
    vmovsd  (%r15,%rcx), %xmm4  # y1_val
    vmovsd  (%r14,%rcx), %xmm5  # x2_val

    # dot_tail += A_val * y1_val
    vmulsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7

    # x2[i] += A_val * y2_j
    vmulsd  %xmm0, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rcx)

    incq    %r9
    cmp     %r12, %r9
    jl      .Ltail_loop

.Linner_end:
    # Reduce vector accumulator (ymm2) horizontally
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2  # xmm2[0] = sum of 4 lanes

    # dot = sum + tail
    vaddsd  %xmm7, %xmm2, %xmm2  # xmm2 = full dot product

    # x1[j] = original_x1[j] + dot
    movq    %r11, %rcx
    shlq    $3, %rcx
    vmovsd  (%r13,%rcx), %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rcx)

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
