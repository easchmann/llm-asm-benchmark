.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Registers at entry (System V AMD64 ABI):
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    # Compute vector_count = n / 4, remainder = n % 4
    movq    %rdi, %r12          # r12 = n
    shrq    $2, %r12            # r12 = n / 4 (vector_count)
    movq    %rdi, %r13
    andq    $3, %r13            # r13 = n % 4 (remainder)

    # x_end_vec = x + vector_count * 32
    movq    %r12, %r11
    shlq    $5, %r11            # r11 = vector_count * 32
    leaq    (%r8, %r11), %r14   # r14 = x_end_vec

    # Initialize row pointers
    movq    %rsi, %rax          # rax = current row of A
    movq    %rdx, %rbx          # rbx = current row of B
    xorq    %r10, %r10          # r10 = row index i = 0

.Louter:
    # Zero vector accumulators for this row
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = sum(A*x)
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = sum(B*x)

    # Reset x pointer to start of vector x
    movq    %r8, %rdx

    # Vectorized inner loop (process 4 doubles per iteration)
    testq   %r12, %r12
    je      .Lvec_done
.Lvec:
    vmovupd (%rax), %ymm4           # load 4 doubles from A
    vmovupd (%rbx), %ymm5           # load 4 doubles from B
    vmovupd (%rdx), %ymm6           # load 4 doubles from x
    vfmadd231pd %ymm6, %ymm4, %ymm2 # ymm2 += A * x
    vfmadd231pd %ymm6, %ymm5, %ymm3 # ymm3 += B * x
    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %rdx
    cmpq    %r14, %rdx
    jne     .Lvec

.Lvec_done:
    # Horizontal reduction of ymm2 -> xmm2 (sum of 4 doubles)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Horizontal reduction of ymm3 -> xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Scalar remainder loop (0-3 elements)
    movq    %r13, %r11          # r11 = remainder count
    testq   %r11, %r11
    je      .Lrem_done
.Lrem:
    movsd   (%rax), %xmm4       # load A[i][j]
    movsd   (%rbx), %xmm5       # load B[i][j]
    movsd   (%rdx), %xmm6       # load x[j]
    mulsd   %xmm6, %xmm4        # A*x
    addsd   %xmm4, %xmm2        # accumulate in xmm2
    mulsd   %xmm6, %xmm5        # B*x
    addsd   %xmm5, %xmm3        # accumulate in xmm3
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %rdx
    decq    %r11
    jne     .Lrem

.Lrem_done:
    # Store tmp[i] = sum(A*x)
    movsd   %xmm2, (%rcx, %r10, 8)

    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    # xmm2 = tmp_i, xmm3 = sum(B*x) = y_i
    mulsd   %xmm0, %xmm2        # alpha * tmp_i
    mulsd   %xmm1, %xmm3        # beta * y_i
    addsd   %xmm2, %xmm3        # y_i = alpha*tmp_i + beta*y_i
    movsd   %xmm3, (%r9, %r10, 8)

    # Next row
    incq    %r10
    cmpq    %rdi, %r10
    jne     .Louter

    # Epilogue: restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
