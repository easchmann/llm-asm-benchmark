.global mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Save parameters in callee-saved registers
    # RDI=n, RSI=x1, RDX=x2, RCX=y_1, R8=y_2, R9=A
    movq    %rdi, %rbx        # %rbx = n
    movq    %rcx, %r12        # %r12 = y_1
    movq    %rsi, %r13        # %r13 = x1
    movq    %r9,  %r14        # %r14 = A
    # %rdx = x2, %r8 = y_2 remain in caller-saved registers

    # Compute row stride in bytes: n * 8
    movq    %rbx, %r10
    salq    $3, %r10          # %r10 = stride = n * 8

    # ---------------------------------------------------------
    # First loop: x1[i] += sum_j A[i][j] * y_1[j]   (row-wise)
    # ---------------------------------------------------------
    movq    %r14, %r11        # %r11 = current row pointer (starts at A)
    xorq    %rdi, %rdi        # i = 0

.LoopRow:
    cmpq    %rbx, %rdi
    jge     .LoopRowDone

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    xorq    %rsi, %rsi            # j = 0

    # Vectorized inner loop (process 4 doubles per iteration)
    movq    %rbx, %rcx
    subq    $4, %rcx              # %rcx = n - 4
    jl      .RowHorizontalSum     # if n < 4, skip vector loop

.RowVectorLoop:
    cmpq    %rcx, %rsi
    jg      .RowHorizontalSum

    vmovupd (%r11,%rsi,8), %ymm2      # load A[i][j..j+3]
    vmovupd (%r12,%rsi,8), %ymm1      # load y_1[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2       # %ymm2 = A * y_1
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate

    addq    $4, %rsi
    jmp     .RowVectorLoop

.RowHorizontalSum:
    # Horizontal sum of %ymm0 (4 doubles) -> scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # add high and low halves
    vpermilpd $1, %xmm0, %xmm1        # swap the two doubles in xmm0 -> xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # %xmm0[0] = total sum

.RowScalarLoop:
    cmpq    %rbx, %rsi
    jge     .RowAddToX1

    movsd   (%r11,%rsi,8), %xmm1
    mulsd   (%r12,%rsi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .RowScalarLoop

.RowAddToX1:
    vaddsd  (%r13,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdi,8)

    addq    %r10, %r11        # advance to next row
    incq    %rdi
    jmp     .LoopRow

.LoopRowDone:

    # ---------------------------------------------------------
    # Second loop: x2[i] += sum_j A[j][i] * y_2[j]   (column-wise)
    # Rewritten as: for each row j, x2[:] += y_2[j] * A[j][:]
    # ---------------------------------------------------------
    movq    %r14, %r11        # %r11 = current row pointer (starts at A)
    xorq    %rdi, %rdi        # j = 0

.LoopCol:
    cmpq    %rbx, %rdi
    jge     .LoopColDone

    # Broadcast y_2[j] to all lanes of %ymm1
    vmovsd  (%r8,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq    %rsi, %rsi        # i = 0

    # Vectorized inner loop (process 4 doubles per iteration)
    movq    %rbx, %rcx
    subq    $4, %rcx
    jl      .ColScalarLoop

.ColVectorLoop:
    cmpq    %rcx, %rsi
    jg      .ColScalarLoop

    vmovupd (%r11,%rsi,8), %ymm2      # load A[j][i..i+3]
    vmovupd (%rdx,%rsi,8), %ymm0      # load x2[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2       # %ymm2 = y_2[j] * A[j][i..i+3]
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate into x2
    vmovupd %ymm0, (%rdx,%rsi,8)      # store back

    addq    $4, %rsi
    jmp     .ColVectorLoop

.ColScalarLoop:
    cmpq    %rbx, %rsi
    jge     .ColNextRow

.ColScalarLoopBody:
    movsd   (%r11,%rsi,8), %xmm2
    mulsd   %xmm1, %xmm2              # %xmm1 holds y_2[j] in low 64 bits
    vaddsd  (%rdx,%rsi,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rsi,8)
    incq    %rsi
    cmpq    %rbx, %rsi
    jl      .ColScalarLoopBody

.ColNextRow:
    addq    %r10, %r11        # advance to next row
    incq    %rdi
    jmp     .LoopCol

.LoopColDone:

    # Epilogue
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
