    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbp          # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
                                # r9 = A

    # Outer loop i = 0 .. n-1
    xorq    %r10, %r10          # i = 0
    movq    %rbp, %r11          # copy n for loop comparisons

.Louter:
    cmpq    %r11, %r10
    jge     .Louter_end

    # Compute row_start = A + i*n*8
    movq    %r10, %rax
    imulq   %rbp, %rax          # i*n
    shlq    $3, %rax            # i*n*8
    leaq    (%r9,%rax), %r8     # row_ptr = A + i*n*8

    # Compute col_start = A + i*8
    leaq    (%r9,%r10,8), %rdi  # col_ptr = A + i*8

    # y1_ptr = y_1, y2_ptr = y_2
    movq    %r14, %rcx          # y1_ptr
    movq    %r15, %rdx          # y2_ptr

    # Zero accumulators (vector)
    vxorpd  %ymm0, %ymm0, %ymm0   # sum1 vector
    vxorpd  %ymm5, %ymm5, %ymm5   # sum2 vector

    # Vector loop: blocks = n / 4
    movq    %rbp, %rax
    shrq    $2, %rax            # blocks = n>>2
    testq   %rax, %rax
    jz      .Lscalar_remainder

.Lvector_loop:
    # Load row_ptr[0..3] and y1_ptr[0..3]
    vmovupd (%r8), %ymm1
    vmovupd (%rcx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    # Load col_ptr[0..3] and y2_ptr[0..3]
    vmovupd (%rdi), %ymm3
    vmovupd (%rdx), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm5

    # Advance pointers
    addq    $32, %r8            # row_ptr += 4*8
    addq    $32, %rcx           # y1_ptr += 4*8
    addq    $32, %rdx           # y2_ptr += 4*8
    # col_ptr += n*8*4
    movq    %rbp, %rsi
    shlq    $3, %rsi            # n*8
    shlq    $2, %rsi            # n*8*4
    addq    %rsi, %rdi

    decq    %rax
    jnz     .Lvector_loop

.Lscalar_remainder:
    # Remaining elements: n % 4
    movq    %rbp, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lreduce

    # Use scalar accumulators separately (xmm6, xmm7) to avoid corrupting vector accumulators
    vxorpd  %xmm6, %xmm6, %xmm6   # scalar sum1
    vxorpd  %xmm7, %xmm7, %xmm7   # scalar sum2

.Lscalar_loop:
    # sum1 += A[i*n+j] * y1[j]
    movsd   (%r8), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm6

    # sum2 += A[j*n+i] * y2[j]
    movsd   (%rdi), %xmm3
    movsd   (%rdx), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm7

    # Advance
    addq    $8, %r8
    addq    $8, %rcx
    addq    $8, %rdx
    movq    %rbp, %rsi
    shlq    $3, %rsi            # n*8
    addq    %rsi, %rdi          # col_ptr += n*8
    decq    %rax
    jnz     .Lscalar_loop

    # Add scalar accumulators to vector accumulators
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm5, %xmm5

.Lreduce:
    # Horizontal reduce ymm0 -> sum1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # Now xmm0[0] is scalar sum1

    # Horizontal reduce ymm5 -> sum2
    vextractf128 $1, %ymm5, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5
    vmovddup %xmm5, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    # Now xmm5[0] is scalar sum2

    # Update x1[i] += sum1
    movq    %r12, %rax
    imulq   $8, %r10, %rcx      # i*8
    addq    %rcx, %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    # Update x2[i] += sum2
    movq    %r13, %rax
    addq    %rcx, %rax
    movsd   (%rax), %xmm2
    addsd   %xmm5, %xmm2
    movsd   %xmm2, (%rax)

    # Next i
    incq    %r10
    jmp     .Louter

.Louter_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mvt, .-mvt
