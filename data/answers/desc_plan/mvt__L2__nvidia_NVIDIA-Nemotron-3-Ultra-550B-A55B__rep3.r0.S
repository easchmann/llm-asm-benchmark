.text
.globl mvt
.type mvt, @function

mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n (long)
    # rsi = x1 (double*)
    # rdx = x2 (double*)
    # rcx = y_1 (const double*)
    # r8  = y_2 (const double*)
    # r9  = A  (const double*)

    movq    %rdi, %rbx        # rbx = n (preserved across loops)

    # Compute n_vec = n & -4 (largest multiple of 4 <= n)
    movq    %rbx, %r15
    andq    $-4, %r15         # r15 = n_vec

    # Compute row stride in bytes = n * 8
    leaq    (%rbx,%rbx,4), %r14   # r14 = n * 5? Wait: n*8 = n*4*2? Better: shift left 3.
    shlq    $3, %r14                # r14 = n * 8 (row_stride)

    # ============================================================
    # Loop 1: x1 += A * y_1
    # ============================================================
    xorq    %r12, %r12        # r12 = i = 0
    movq    %r9, %r13         # r13 = current row pointer (A + i*n)

.loop1_outer:
    cmpq    %rbx, %r12
    jge     .loop1_outer_done

    # Clear vector accumulator ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %r10, %r10        # r10 = j = 0

.loop1_vec:
    cmpq    %r15, %r10
    jge     .loop1_scalar

    # Load 4 elements of y_1 (starting at j)
    vmovupd (%rcx,%r10,8), %ymm1
    # Load 4 elements of current row of A
    vmovupd (%r13,%r10,8), %ymm2
    # Multiply
    vmulpd  %ymm1, %ymm2, %ymm2
    # Accumulate
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %r10
    jmp     .loop1_vec

.loop1_scalar:
    # Horizontal sum of ymm0 into xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd  %xmm0, %xmm0      # low 64 bits of ymm0 now hold the sum

    # Scalar remainder loop
    cmpq    %rbx, %r10
    jge     .loop1_scalar_done

.loop1_scalar_body:
    movsd   (%rcx,%r10,8), %xmm1
    mulsd   (%r13,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    cmpq    %rbx, %r10
    jl      .loop1_scalar_body

.loop1_scalar_done:
    # Add to x1[i]
    addsd   (%rsi,%r12,8), %xmm0
    movsd   %xmm0, (%rsi,%r12,8)

    # Next row
    incq    %r12
    addq    %r14, %r13        # r13 += row_stride
    jmp     .loop1_outer

.loop1_outer_done:

    # ============================================================
    # Loop 2: x2 += A^T * y_2
    # ============================================================
    movq    %r9, %r13         # reset row pointer to start of A
    xorq    %r12, %r12        # r12 = i = 0

.loop2_outer:
    cmpq    %rbx, %r12
    jge     .loop2_outer_done

    # Broadcast y_2[i] to all lanes of ymm0
    vbroadcastsd (%r8,%r12,8), %ymm0

    xorq    %r10, %r10        # r10 = j = 0

.loop2_vec:
    cmpq    %r15, %r10
    jge     .loop2_scalar

    # Load 4 elements of x2
    vmovupd (%rdx,%r10,8), %ymm1
    # Load 4 elements of current row of A
    vmovupd (%r13,%r10,8), %ymm2
    # Multiply row by y_2[i]
    vmulpd  %ymm0, %ymm2, %ymm2
    # Add to x2
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store back to x2
    vmovupd %ymm1, (%rdx,%r10,8)

    addq    $4, %r10
    jmp     .loop2_vec

.loop2_scalar:
    # Scalar remainder: y_2[i] is in low lane of ymm0 (xmm0)
    vmovsd  %xmm0, %xmm0      # ensure xmm0 has the scalar (already there)

    cmpq    %rbx, %r10
    jge     .loop2_scalar_done

.loop2_scalar_body:
    movsd   (%rdx,%r10,8), %xmm1
    movsd   (%r13,%r10,8), %xmm2
    mulsd   %xmm0, %xmm2      # multiply by y_2[i]
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx,%r10,8)
    incq    %r10
    cmpq    %rbx, %r10
    jl      .loop2_scalar_body

.loop2_scalar_done:
    # Next row
    incq    %r12
    addq    %r14, %r13        # r13 += row_stride
    jmp     .loop2_outer

.loop2_outer_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
