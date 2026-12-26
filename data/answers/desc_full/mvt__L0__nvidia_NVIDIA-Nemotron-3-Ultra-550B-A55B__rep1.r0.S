.text
.globl mvt
.type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Parameters:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    movq    %rdi, %rbx        # rbx = n (callee-saved)
    movq    %r9,  %r12        # r12 = A
    movq    %rcx, %r13        # r13 = y_1
    movq    %rsi, %r14        # r14 = x1
    movq    %rdx, %r15        # r15 = x2
    # r8 = y_2 (keep in r8)

    # row_stride = n * 8 (bytes per row)
    leaq    (%rbx,%rbx,8), %r10   # r10 = n*8? Wait: n*8 = n*8. leaq (%rbx,%rbx,8) = rbx + rbx*8 = 9*rbx. Wrong.
    # Correct: leaq (,%rbx,8), %r10
    leaq    (,%rbx,8), %r10       # r10 = n * 8

    # n_vec = n & -4 (largest multiple of 4 <= n)
    movq    %rbx, %r9
    andq    $-4, %r9              # r9 = n_vec

    # ============================================================
    # First loop: x1 += A * y_1   (row-major access)
    # ============================================================
    movq    %r12, %r11            # r11 = current row pointer (starts at A)
    xorq    %rdi, %rdi            # i = 0

.loop_i1:
    cmpq    %rbx, %rdi
    jge     .done_loop1

    # Vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized inner loop over j (step 4)
    xorq    %rsi, %rsi            # j = 0
.vec_loop_j1:
    cmpq    %r9, %rsi
    jge     .after_vec_j1

    vmovupd (%r13,%rsi,8), %ymm1      # load y_1[j..j+3]
    vmovupd (%r11,%rsi,8), %ymm2      # load A[i*n + j .. +3]
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = y_1 * A
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %rsi
    jmp     .vec_loop_j1

.after_vec_j1:
    # Horizontal sum of ymm0 -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = sum of 4 elements

    # Scalar remainder loop
.scalar_loop_j1:
    cmpq    %rbx, %rsi
    jge     .inner_done1

    movsd   (%r13,%rsi,8), %xmm1      # y_1[j]
    mulsd   (%r11,%rsi,8), %xmm1      # * A[i*n+j]
    addsd   %xmm1, %xmm0              # accumulate into scalar sum
    incq    %rsi
    jmp     .scalar_loop_j1

.inner_done1:
    # x1[i] += sum
    movsd   (%r14,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%rdi,8)

    # Next row
    addq    %r10, %r11                # r11 += row_stride
    incq    %rdi
    jmp     .loop_i1

.done_loop1:

    # ============================================================
    # Second loop: x2 += A^T * y_2   (column access -> row-wise outer loop)
    # ============================================================
    movq    %r12, %r11            # r11 = current row pointer (starts at A)
    xorq    %rdi, %rdi            # j = 0

.loop_j2:
    cmpq    %rbx, %rdi
    jge     .done_loop2

    # Broadcast y_2[j] to all lanes of ymm0
    vbroadcastsd (%r8,%rdi,8), %ymm0

    # Vectorized inner loop over i (step 4)
    xorq    %rsi, %rsi            # i = 0
.vec_loop_i2:
    cmpq    %r9, %rsi
    jge     .scalar_loop_i2

    vmovupd (%r11,%rsi,8), %ymm1      # load A[j*n + i .. +3]
    vmovupd (%r15,%rsi,8), %ymm2      # load x2[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # ymm1 = A * y_2[j]
    vaddpd  %ymm1, %ymm2, %ymm2       # ymm2 += ymm1
    vmovupd %ymm2, (%r15,%rsi,8)      # store x2[i..i+3]
    addq    $4, %rsi
    jmp     .vec_loop_i2

.scalar_loop_i2:
    cmpq    %rbx, %rsi
    jge     .next_j2

    movsd   (%r11,%rsi,8), %xmm1      # A[j*n+i]
    mulsd   %xmm0, %xmm1              # * y_2[j] (xmm0 holds broadcast low 64 bits)
    addsd   (%r15,%rsi,8), %xmm1      # + x2[i]
    movsd   %xmm1, (%r15,%rsi,8)      # store x2[i]
    incq    %rsi
    jmp     .scalar_loop_i2

.next_j2:
    addq    %r10, %r11                # next row
    incq    %rdi
    jmp     .loop_j2

.done_loop2:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
