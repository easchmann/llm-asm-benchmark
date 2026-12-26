    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments (System V x86-64):
    #   %rdi = n
    #   %rsi = L (const double*)
    #   %rdx = x (const double*)
    #   %rcx = y (double*)
    #
    # n >= 1

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # 5 pushes -> rsp off by 40; originally 16-aligned, now rsp % 16 == 8.
    # We don't use the stack for spills in the final approach, but keep aligned.
    # Actually we'll avoid stack spills by using xmm registers carefully.

    # %r13 = n
    movq    %rdi, %r13
    # %r12 = i = 0
    xorl    %r12d, %r12d
    # %r11 = n*8 (row stride in bytes)
    movq    %rdi, %r11
    shlq    $3, %r11
    # %r14 = row_ptr = L
    movq    %rsi, %r14
    # %r15 = y_ptr = y
    movq    %rcx, %r15
    # %rbx = x_base
    movq    %rdx, %rbx

.L_outer:
    # i is in %r12, n is in %r13
    cmpq    %r12, %r13
    je      .L_done

    # len = i + 1
    movq    %r12, %r10
    incq    %r10            # %r10 = len = i+1 (remaining count)

    # row_ptr is already in %r14
    # x_ptr starts at x_base
    movq    %rbx, %rax      # %rax = x + 0

    # Initialize accumulators
    # Vector accumulator %ymm0 = 0
    vmovapd %xmm0, %xmm0    # zero low 128
    vinsertf128 $0, %xmm0, %ymm0, %ymm0  # zero high 128
    # Actually simpler: vpxor %ymm0, %ymm0
    vpxor   %ymm0, %ymm0
    # Scalar tail accumulator: use %xmm4 (low 64 bits as scalar double)
    vmovapd %xmm4, %xmm4    # zero (we'll only use low 64 as scalar, but clear all)

    # Main vector loop: process 4 at a time while %r10 >= 4
.L_inner_vec:
    cmpq    $4, %r10
    jl      .L_tail

    # Load 4 doubles from L row
    vmovupd 0(%r14), %ymm5
    # Load 4 doubles from x
    vmovupd 0(%rax), %ymm6
    # Multiply
    vmulpd  %ymm5, %ymm6, %ymm6
    # Add to accumulator
    vaddpd  %ymm6, %ymm0, %ymm0
    # Advance
    addq    $32, %r14
    addq    $32, %rax
    subq    $4, %r10
    jmp     .L_inner_vec

.L_tail:
    # Handle remaining 0-3 elements with scalar operations
    # %r10 = remaining count (0, 1, 2, or 3)
    # Use %xmm4 as scalar accumulator (low 64 bits)
    # It was zeroed above.
.L_tail_loop:
    cmpq    $0, %r10
    je      .L_reduce
    # Load L[i][j] scalar
    movsd   0(%r14), %xmm5
    # Load x[j] scalar
    movsd   0(%rax), %xmm6
    # Multiply
    mulsd   %xmm5, %xmm6
    # Add to scalar accumulator (%xmm4 low 64)
    addsd   %xmm6, %xmm4
    # Advance
    addq    $8, %r14
    addq    $8, %rax
    decq    %r10
    jmp     .L_tail_loop

.L_reduce:
    # Now %ymm0 has vector sum (4 lanes), %xmm4 has scalar tail sum (in low 64 bits)
    # Horizontal sum of %ymm0:
    # Extract low 128 to %xmm5, high 128 to %xmm6
    vmovdqa %xmm5, %xmm5    # placeholder, we'll use extract
    # vextractf128 $0, %ymm0, %xmm5
    vextractf128 $0, %ymm0, %xmm5
    vextractf128 $1, %ymm0, %xmm6
    # %xmm5 = low 2 doubles, %xmm6 = high 2 doubles
    # Add: %xmm5 += %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    # Now %xmm5 has 2 doubles: [sum_lo+sum_hi_lane0, sum_lo+sum_hi_lane1]
    # Actually: xmm5.lane0 = ymm0.lane0 + ymm0.lane2
    #           xmm5.lane1 = ymm0.lane1 + ymm0.lane3
    # We want the sum of all 4. Add the two lanes of %xmm5.
    # Shuffle: %xmm6 = %xmm5, swap lanes
    vmovapd %xmm5, %xmm6
    vshufpd $1, %xmm5, %xmm6   # swap: xmm6 = [xmm5.lane1, xmm5.lane0]
    vaddpd  %xmm6, %xmm5, %xmm5
    # Now %xmm5 lane0 = lane1 = total vector sum
    # Add scalar tail sum from %xmm4
    addsd   %xmm4, %xmm5
    # Store result to y[i]
    movsd   %xmm5, 0(%r15)

    # Update for next row
    addq    %r11, %r14    # row_ptr += n*8
    addq    $8, %r15      # y_ptr += 8
    incq    %r12          # i += 1
    jmp     .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
