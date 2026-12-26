    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Arguments:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp, 
    # stack: x, y (at 8(%rsp), 16(%rsp))

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                      # align stack

    # Save arguments
    movq    %rdi, %r12                     # n
    movsd   %xmm0, -8(%rbp)               # alpha
    movsd   %xmm1, -16(%rbp)              # beta
    movq    %rcx, %r13                    # A
    movq    %r8, %r14                     # B
    movq    %r9, %r15                     # tmp
    movq    16(%rbp), %rbx                # x
    movq    24(%rbp), %rcx                # y

    # Initialize x vector into register? Not practical for arbitrary n
    # We'll compute column-wise

    xorl    %eax, %eax                    # i = 0

.Louter_loop:
    cmpq    %r12, %rax
    jge     .Ldone

    # Prepare accumulators in YMM registers
    vxorpd  %ymm0, %ymm0, %ymm0           # tmp_acc = 0
    vxorpd  %ymm1, %ymm1, %ymm1           # y_acc = 0

    xorl    %ecx, %ecx                    # j = 0

.Linner_loop:
    # Load x[j]
    movsd   (%rbx,%rcx,8), %xmm2          # x[j]
    vbroadcastsd %xmm2, %ymm2            # broadcast x[j] to all lanes

    # Load A[i*n + j] and B[i*n + j] (for 4 elements at a time using AVX2)
    # We'll unroll by 4
    leaq    (%r13,%rax,8), %rdx           # A_row = A + i*8 (for double)
    imulq   %r12, %rax                   # i*n (careful: n*8 bytes)

    # Actually let's recompute properly: address = base + (i*n + j)*8
    movq    %r12, %r10
    imulq   %rax, %r10                    # i*n
    leaq    (%r13,%r10,8), %r11           # A + i*n*8
    leaq    (%r14,%r10,8), %r8            # B + i*n*8

    # Now handle j loop with 4 elements at a time
    movq    %r12, %r9                     # n
    xorl    %ecx, %ecx                    # j = 0

.Linner_4:
    cmpq    $4, %r9
    jl      .Linner_remainder

    # Load 4 doubles from A
    vmovupd (%r11,%rcx,8), %ymm3          # A[i*n + j..j+3]
    # Load 4 doubles from B
    vmovupd (%r8,%rcx,8), %ymm4           # B[i*n + j..j+3]

    # Multiply by broadcasted x[j..j+3] - but x is not contiguous in j,
    # so we need to load each x[j..j+3] separately.
    # Since j increments by 4, we need 4 consecutive x values.
    movsd   (%rbx,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3           # A*x
    vaddpd  %ymm3, %ymm0, %ymm0           # tmp_acc += A*x

    movsd   (%rbx,%rcx,8), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd  %ymm6, %ymm4, %ymm4           # B*x
    vaddpd  %ymm4, %ymm1, %ymm1           # y_acc += B*y

    # Update for next 4
    addq    $4, %rcx
    subq    $4, %r9
    jmp     .Linner_4

.Linner_remainder:
    testq   %r9, %r9
    jz      .Linner_done

    # Handle remaining elements scalar
.Linner_scalar:
    movsd   (%r11,%rcx,8), %xmm3          # A[i*n + j]
    movsd   (%r8,%rcx,8), %xmm4           # B[i*n + j]
    movsd   (%rbx,%rcx,8), %xmm5          # x[j]

    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm0                  # tmp_acc += A*x
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1                  # y_acc += B*x

    incq    %rcx
    decq    %r9
    jnz     .Linner_scalar

.Linner_done:
    # Reduce YMM accumulators to scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovsd  %xmm0, (%r15,%rax,8)          # tmp[i] = sum

    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovsd  %xmm1, (%rcx,%rax,8)          # y[i] = sum

    # Now apply alpha*tmp[i] + beta*y[i]
    movsd   -8(%rbp), %xmm2               # alpha
    movsd   (%r15,%rax,8), %xmm3           # tmp[i]
    mulsd   %xmm2, %xmm3                   # alpha*tmp[i]
    movsd   -16(%rbp), %xmm4              # beta
    movsd   (%rcx,%rax,8), %xmm5           # y[i]
    mulsd   %xmm4, %xmm5                   # beta*y[i]
    addsd   %xmm3, %xmm5                   # alpha*tmp[i] + beta*y[i]
    movsd   %xmm5, (%rcx,%rax,8)           # store result

    addq    $1, %rax
    jmp     .Louter_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
