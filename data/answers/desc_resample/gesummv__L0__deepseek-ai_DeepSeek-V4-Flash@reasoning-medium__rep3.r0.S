    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    // Save callee-saved registers that we will use.
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments:
    //   rdi = n
    //   xmm0 = alpha
    //   xmm1 = beta
    //   rsi = A
    //   rdx = B
    //   rcx = tmp
    //   r8  = x
    //   r9  = y

    // Save n in r10 (caller-saved, free to modify)
    movq    %rdi, %r10          // r10 = n
    // Save A_row, B_row
    movq    %rsi, %r12          // r12 = A (current row pointer)
    movq    %rdx, %r13          // r13 = B (current row pointer)
    // row_stride = n * 8
    movq    %r10, %r14
    shlq    $3, %r14            // r14 = n * 8

    // i = 0
    xorl    %r11d, %r11d        // r11 = i

.Louter_loop:
    cmpq    %r10, %r11          // i < n ?
    jge     .Lend

    // Initialize vector accumulators for this row
    vxorpd  %ymm2, %ymm2, %ymm2    // tmp_acc = 0 (4 doubles)
    vxorpd  %ymm3, %ymm3, %ymm3    // y_acc   = 0

    // j = 0
    xorl    %edi, %edi          // rdi = j

    // Vector limit = n - 4, if n < 4 we skip vector loop
    movq    %r10, %r15
    subq    $4, %r15            // r15 = n - 4 (signed)

    cmpq    %r15, %rdi          // j <= n-4 ?
    jg      .Lafter_vector      // if not, skip vector loop

.Lvector_loop:
    // Load 4 elements from x[j..j+3]
    vmovupd (%r8,%rdi,8), %ymm4
    // Load 4 elements from A row and B row
    vmovupd (%r12,%rdi,8), %ymm5
    vmovupd (%r13,%rdi,8), %ymm6

    // tmp_acc += A * x
    vmulpd  %ymm4, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    // y_acc   += B * x
    vmulpd  %ymm4, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $4, %rdi            // j += 4
    cmpq    %r15, %rdi          // j <= n-4 ?
    jle     .Lvector_loop

.Lafter_vector:
    // Reduce ymm2 and ymm3 to scalars
    // tmp_sum (xmm2)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    // y_sum (xmm3)
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    // Scalar tail: process remaining j = rdi .. n-1
    vxorpd  %xmm4, %xmm4, %xmm4    // tmp_rem = 0
    vxorpd  %xmm5, %xmm5, %xmm5    // y_rem   = 0

.Lscalar_loop:
    cmpq    %r10, %rdi          // j < n ?
    jge     .Lend_scalar

    vmovsd  (%r8,%rdi,8), %xmm6    // x[j]
    vmovsd  (%r12,%rdi,8), %xmm7   // A[i,j]
    vmulsd  %xmm6, %xmm7, %xmm8    // A*x
    vaddsd  %xmm8, %xmm4, %xmm4    // tmp_rem += A*x

    vmovsd  (%r13,%rdi,8), %xmm7   // B[i,j]
    vmulsd  %xmm6, %xmm7, %xmm8    // B*x
    vaddsd  %xmm8, %xmm5, %xmm5    // y_rem += B*x

    incq    %rdi
    jmp     .Lscalar_loop

.Lend_scalar:
    // Add scalar tail sums to reduced sums
    vaddsd  %xmm4, %xmm2, %xmm2    // tmp_sum = tmp_sum + tmp_rem
    vaddsd  %xmm5, %xmm3, %xmm3    // y_sum   = y_sum   + y_rem

    // Compute y[i] = alpha * tmp_sum + beta * y_sum
    vmulsd  %xmm0, %xmm2, %xmm4    // alpha * tmp_sum
    vmulsd  %xmm1, %xmm3, %xmm5    // beta * y_sum
    vaddsd  %xmm4, %xmm5, %xmm5    // result

    // Store outputs
    vmovsd  %xmm2, (%rcx)          // tmp[i] = tmp_sum
    vmovsd  %xmm5, (%r9)           // y[i]   = result

    // Advance pointers for next row
    addq    $8, %rcx               // tmp++
    addq    $8, %r9                // y++
    addq    %r14, %r12             // A_row += row_stride
    addq    %r14, %r13             // B_row += row_stride

    incq    %r11                   // i++
    jmp     .Louter_loop

.Lend:
    // Clear upper parts of YMM registers to avoid transition penalties
    vzeroupper
    // Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size gesummv, .-gesummv
