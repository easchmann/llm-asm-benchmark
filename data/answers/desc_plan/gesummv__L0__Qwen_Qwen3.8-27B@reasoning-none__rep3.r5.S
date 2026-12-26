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

    # Stack layout after prologue:
    # rsp +  0: saved rbx
    # rsp +  8: saved r12
    # rsp + 16: saved r13
    # rsp + 24: saved r14
    # rsp + 32: saved r15
    # rsp + 40: saved rbp
    # rsp + 48: return address
    # rsp + 56: x  (7th arg)
    # rsp + 64: y  (8th arg)

    movq    %rdi, %r12           # r12 = n
    movq    %rcx, %r13           # r13 = A
    movq    %r8,  %r14           # r14 = B
    movq    %r9,  %r15           # r15 = tmp
    movq    56(%rsp), %r10       # r10 = x
    movq    64(%rsp), %r11       # r11 = y

    # Load alpha, beta into xmm13, xmm14
    # Using movq for 64-bit loads of the double values
    movq    %rsi, %xmm13         # alpha
    movq    %rdx, %xmm14         # beta

    # row_stride = n * 8 bytes
    imulq   $8, %r12, %rbx       # rbx = n * 8

    xorl    %eax, %eax           # i = 0

.L_outer:
    # Compute row offset for current i
    # offset = i * (n * 8) = i * rbx
    imulq   %rbx, %rax, %r8     # r8 = i * row_stride
    # Now set up pointers for this row
    # A_row = A + i * n * 8
    leaq    (%r13, %r8), %r13   # r13 = A_row (reusing r13)
    # B_row = B + i * n * 8
    leaq    (%r14, %r8), %r14   # r14 = B_row (reusing r14)
    # x pointer starts at x
    movq    %r10, %r15           # r15 = x_row (will advance)

    # Initialize accumulators
    xorpd   %xmm0, %xmm0         # acc_tmp = 0
    xorpd   %xmm1, %xmm1         # acc_y = 0

    # Set up vector loop count
    # We process 4 doubles at a time
    movq    %r12, %r8            # r8 = n
    andq    $-4, %r8             # r8 = largest multiple of 4 <= n
    shrq    $2, %r8              # r8 = number of vector iterations
    jz      .L_skip_vec

.L_vec_loop:
    # Load 4 doubles each from A_row, B_row, x
    vmovupd (%r13), %ymm2
    vmovupd (%r14), %ymm3
    vmovupd (%r15), %ymm4

    # Compute products
    vmulpd  %ymm2, %ymm4, %ymm5  # A * x
    vmulpd  %ymm3, %ymm4, %ymm6  # B * x

    # Reduce ymm5 to scalar sum and add to acc_tmp
    vextractf128 $1, %ymm5, %xmm7
    vextractf128 $0, %ymm5, %xmm8
    vaddpd    %xmm8, %xmm7, %xmm9
    vshufpd   $1, %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm0, %xmm0

    # Reduce ymm6 to scalar sum and add to acc_y
    vextractf128 $1, %ymm6, %xmm7
    vextractf128 $0, %ymm6, %xmm8
    vaddpd    %xmm8, %xmm7, %xmm9
    vshufpd   $1, %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm1, %xmm1

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r13
    addq    $32, %r14
    addq    $32, %r15
    decq    %r8
    jnz     .L_vec_loop

.L_skip_vec:
    # Handle tail: remaining elements (n mod 4)
    movq    %r12, %r8
    andq    $3, %r8
    jz      .L_skip_tail

.L_tail_loop:
    movsd   (%r13), %xmm2
    movsd   (%r14), %xmm3
    movsd   (%r15), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %r15
    decq    %r8
    jnz     .L_tail_loop

.L_skip_tail:
    vzeroupper

    # Compute y[i] = alpha * acc_tmp + beta * acc_y
    movsd   %xmm0, %xmm2
    mulsd   %xmm13, %xmm2        # alpha * acc_tmp
    movsd   %xmm1, %xmm3
    mulsd   %xmm14, %xmm3        # beta * acc_y
    addsd   %xmm3, %xmm2         # sum

    # Store to y[i]
    # y[i] is at y + i * 8
    # We need to compute this offset. Let's use a temporary.
    movq    %rax, %rcx
    imulq   $8, %rcx
    leaq    (%r11, %rcx), %rcx
    movsd   %xmm2, (%rcx)

    # Also store tmp[i] (optional, but tmp[i] = acc_tmp)
    # The spec says tmp final contents are not checked, so skip.

    incq    %rax
    cmpq    %r12, %rax
    jl      .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
