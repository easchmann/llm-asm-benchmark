    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y

    # Save scalar alpha and beta for the tail loop
    vmovapd %xmm0, %xmm9
    vmovapd %xmm1, %xmm10

    # Broadcast alpha and beta into YMM registers for vector loop
    vbroadcastsd %xmm9, %ymm4
    vbroadcastsd %xmm10, %ymm5

    # r13 = n
    movq    %rdi, %r13
    testq   %r13, %r13
    jle     .Ldone              # n <= 0 -> return

    # rbx = n * 8  (row stride in bytes)
    movq    %r13, %rbx
    shlq    $3, %rbx

    # r14 = A, r15 = B
    movq    %rsi, %r14
    movq    %rdx, %r15

    # r12 = i (row index)
    xorq    %r12, %r12

.Lrow:
    # xmm8 = 0.0  (scalar accumulator for the current row)
    vxorpd  %xmm8, %xmm8, %xmm8

    # Check if n is at least 4
    movq    %r13, %rax
    cmpq    $4, %rax
    jl      .Lno_vector

    # Vector loop count = floor(n / 4) * 4
    movq    %r13, %r11
    andq    $~3, %r11           # r11 = n & ~3

    # Zero vector accumulators
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    # rcx = j (loop counter)
    xorq    %rcx, %rcx

.Lvector_loop:
    # Load A[j:j+4] and x[j:j+4]
    vmovupd (%r14,%rcx,8), %ymm0
    vmovupd (%r8,%rcx,8), %ymm1
    # A_vec * x_vec
    vmulpd  %ymm1, %ymm0, %ymm0
    # alpha * A_vec * x_vec
    vmulpd  %ymm4, %ymm0, %ymm0
    # acc1 += ...
    vaddpd  %ymm0, %ymm6, %ymm6

    # Load B[j:j+4]
    vmovupd (%r15,%rcx,8), %ymm2
    # B_vec * x_vec (x_vec still in ymm1)
    vmulpd  %ymm1, %ymm2, %ymm2
    # beta * B_vec * x_vec
    vmulpd  %ymm5, %ymm2, %ymm2
    # acc2 += ...
    vaddpd  %ymm2, %ymm7, %ymm7

    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .Lvector_loop

    # Combine acc1 and acc2
    vaddpd  %ymm7, %ymm6, %ymm6

    # Horizontally reduce ymm6 to a single double
    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm0   # low128 + high128
    vhaddpd %xmm0, %xmm0, %xmm0   # sum of the two lanes
    vaddsd  %xmm0, %xmm8, %xmm8   # add to scalar accumulator

    jmp     .Lscalar_tail

.Lno_vector:
    # n < 4, start scalar loop from j = 0
    xorq    %rcx, %rcx

.Lscalar_tail:
    # Handle remaining elements (j = rcx .. n-1)
    cmpq    %r13, %rcx
    jge     .Lstore_result

.Ltail_loop:
    # Load a, b, and xv
    vmovsd  (%r14,%rcx,8), %xmm0   # a
    vmovsd  (%r15,%rcx,8), %xmm1   # b
    vmovsd  (%r8,%rcx,8), %xmm2    # xv

    # a * xv
    vmulsd  %xmm2, %xmm0, %xmm0
    # alpha * a * xv
    vmulsd  %xmm9, %xmm0, %xmm0

    # b * xv
    vmulsd  %xmm2, %xmm1, %xmm1
    # beta * b * xv
    vmulsd  %xmm10, %xmm1, %xmm1

    # term = alpha*a*xv + beta*b*xv
    vaddsd  %xmm1, %xmm0, %xmm0
    # sum += term
    vaddsd  %xmm0, %xmm8, %xmm8

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ltail_loop

.Lstore_result:
    # y[i] = sum
    vmovsd  %xmm8, (%r9,%r12,8)

    # Advance row pointers by row stride
    addq    %rbx, %r14
    addq    %rbx, %r15

    # i++
    incq    %r12
    cmpq    %r13, %r12
    jl      .Lrow

.Ldone:
    vzeroupper                  # Avoid AVX-SSE transition penalties
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
