    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments:
    # rdi = n (long)
    # rsi = L (double*)
    # rdx = x (double*)
    # rcx = y (double*)

    # Compute row_stride = n * 8
    movq    %rdi, %r14          # r14 = n
    shlq    $3, %r14            # r14 = n*8 (row stride in bytes)

    # n is at least 1 per spec
    # Prepare for outer loop
    xorq    %r8, %r8            # i = 0 (row index)
    movq    %rsi, %r10          # row_ptr = L + 0
    movq    %rcx, %r13          # y_ptr = y

.Louter:
    # Initialize accumulator to 0.0 in ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Set up inner loop pointers
    movq    %r10, %r11          # L_row = row_ptr
    movq    %rdx, %r12          # x_ptr = x

    # j = 0
    xorq    %r9, %r9

    # Main vector loop: while (j+3 <= i)
    # Compute remaining = i - j
    movq    %r8, %rax
    subq    %r9, %rax           # rax = i - j
    cmpq    $3, %rax
    jl      .Lscalar            # if i-j < 3, skip vector loop

.Lvector:
    # Load 4 doubles from L_row (r11) and x_ptr (r12)
    vmovupd (%r11), %ymm1
    vmovupd (%r12), %ymm2

    # Multiply and add to accumulator
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Advance pointers
    addq    $32, %r11           # 4 * 8 bytes
    addq    $32, %r12
    addq    $4, %r9             # j += 4

    # Check loop condition again
    movq    %r8, %rax
    subq    %r9, %rax
    cmpq    $3, %rax
    jge     .Lvector

.Lscalar:
    # Sum the 4 components of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = low2 + high2
    vmovddup %xmm0, %xmm1          # xmm1 = [x0, x0] (duplicate low)
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 = x0 + x1 (low)
    # Now xmm0[0] = sum of all 4 vector components

    # Scalar remainder: while (j <= i)
    cmpq    %r8, %r9
    jg      .Lstore             # if j > i, done with inner loop

.Lscalar_loop:
    # Load scalar L[i][j] and x[j]
    movsd   (%r11), %xmm1
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Advance pointers and j
    addq    $8, %r11
    addq    $8, %r12
    incq    %r9

    cmpq    %r8, %r9
    jle     .Lscalar_loop

.Lstore:
    # Store result to y[i]
    vmovsd  %xmm0, (%r13)

    # Advance to next row
    addq    %r14, %r10          # row_ptr += row_stride
    addq    $8, %r13            # y_ptr += 8
    incq    %r8                 # i++

    cmpq    %rdi, %r8
    jl      .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmv, .-trmv
