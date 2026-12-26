.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %r11            # r11 = n
    movq    %rsi, %r12            # r12 = A base
    movq    %rdx, %r13            # r13 = B base
    movq    %r8,  %r14            # r14 = x base
    movq    %rcx, %r15            # r15 = tmp base
    movq    %r9,  %rbx            # rbx = y base

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm2    # ymm2 = alpha (4 copies)
    vbroadcastsd  %xmm1, %ymm3    # ymm3 = beta  (4 copies)

    # Compute row stride in bytes (n * 8)
    movq    %r11, %rax
    shlq    $3, %rax              # rax = n * 8

    # Vector loop limit (largest multiple of 4 <= n)
    movq    %r11, %r8
    andq    $-4, %r8              # r8 = n & ~3

    # Initialize row pointers
    movq    %r12, %rsi            # rsi = current A row
    movq    %r13, %rdx            # rdx = current B row

    xorq    %r10, %r10            # i = 0

.outer_loop:
    cmpq    %r10, %r11
    jle     .outer_end

    # Zero vector accumulators for tmp_i and y_i
    vxorpd  %ymm0, %ymm0, %ymm0   # tmp_acc = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # y_acc   = 0

    xorq    %rdi, %rdi            # j = 0

.vec_loop:
    cmpq    %rdi, %r8
    jle     .scalar_loop

    # Load 4 doubles from x, A row, B row
    vmovupd (%r14,%rdi,8), %ymm4      # x[j:j+4]
    vmovupd (%rsi,%rdi,8), %ymm5      # A[i,j:j+4]
    vmovupd (%rdx,%rdi,8), %ymm6      # B[i,j:j+4]

    # Multiply and accumulate
    vmulpd  %ymm4, %ymm5, %ymm5       # A * x
    vaddpd  %ymm5, %ymm0, %ymm0       # tmp_acc += A*x
    vmulpd  %ymm4, %ymm6, %ymm6       # B * x
    vaddpd  %ymm6, %ymm1, %ymm1       # y_acc   += B*x

    addq    $4, %rdi
    jmp     .vec_loop

.scalar_loop:
    cmpq    %rdi, %r11
    jle     .horizontal_sum

    # Scalar remainder
    movsd   (%r14,%rdi,8), %xmm4          # x[j]
    movsd   (%rsi,%rdi,8), %xmm5          # A[i,j]
    movsd   (%rdx,%rdi,8), %xmm6          # B[i,j]

    mulsd   %xmm4, %xmm5                  # A*x
    addsd   %xmm5, %xmm0                  # tmp_acc[0] += A*x
    mulsd   %xmm4, %xmm6                  # B*x
    addsd   %xmm6, %xmm1                  # y_acc[0]   += B*x

    incq    %rdi
    jmp     .scalar_loop

.horizontal_sum:
    # Horizontal sum of ymm0 (tmp_acc) -> xmm4 (tmp_i)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm4                  # tmp_i

    # Horizontal sum of ymm1 (y_acc) -> xmm5 (y_i)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm5                  # y_i

    # y_i = alpha * tmp_i + beta * y_i
    mulsd   %xmm2, %xmm4                  # alpha * tmp_i (xmm2 low = alpha)
    mulsd   %xmm3, %xmm5                  # beta * y_i    (xmm3 low = beta)
    addsd   %xmm4, %xmm5                  # y_i = alpha*tmp_i + beta*y_i

    # Store results
    vmovsd  %xmm4, (%r15,%r10,8)          # tmp[i] = tmp_i
    vmovsd  %xmm5, (%rbx,%r10,8)          # y[i]   = y_i

    # Next row
    incq    %r10
    addq    %rax, %rsi                    # A row pointer += n*8
    addq    %rax, %rdx                    # B row pointer += n*8
    jmp     .outer_loop

.outer_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
