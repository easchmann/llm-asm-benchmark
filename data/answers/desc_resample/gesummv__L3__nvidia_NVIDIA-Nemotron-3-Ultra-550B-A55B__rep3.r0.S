.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
    movq    %rdi, %r12            # r12 = n
    movq    %rsi, %r13            # r13 = A (will become A_cur)
    movq    %rdx, %r14            # r14 = B (will become B_cur)
    movq    %r8,  %r15            # r15 = x
    # r9 = y (keep)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    # Compute row stride in bytes: stride = n * 8
    movq    %r12, %r11
    salq    $3, %r11              # r11 = stride

    # Outer loop over rows i = 0..n-1
    xorq    %rbx, %rbx            # i = 0
.Louter:
    cmpq    %r12, %rbx
    jge     .Louter_end

    # Zero vector accumulators for this row
    vxorpd  %ymm5, %ymm5, %ymm5   # sumA_vec
    vxorpd  %ymm6, %ymm6, %ymm6   # sumB_vec

    # Inner vector loop (process 4 columns at a time)
    xorq    %r10, %r10            # j = 0
.Linner_vec:
    leaq    4(%r10), %rax
    cmpq    %r12, %rax
    jg      .Linner_vec_end       # exit if j+4 > n

    # Load 4 elements from x, A_row, B_row
    vmovupd (%r15,%r10,8), %ymm2          # x[j:j+3]
    vmovupd (%r13,%r10,8), %ymm3          # A[i][j:j+3]
    vmovupd (%r14,%r10,8), %ymm4          # B[i][j:j+3]

    # Scale A by alpha, B by beta
    vmulpd  %ymm0, %ymm3, %ymm3           # ymm3 = alpha * A
    vmulpd  %ymm1, %ymm4, %ymm4           # ymm4 = beta * B

    # Multiply by x and accumulate
    vmulpd  %ymm2, %ymm3, %ymm3           # ymm3 = (alpha*A) * x
    vaddpd  %ymm3, %ymm5, %ymm5           # sumA_vec += ymm3
    vmulpd  %ymm2, %ymm4, %ymm4           # ymm4 = (beta*B) * x
    vaddpd  %ymm4, %ymm6, %ymm6           # sumB_vec += ymm4

    addq    $4, %r10
    jmp     .Linner_vec

.Linner_vec_end:
    # Remainder loop (scalar) for remaining columns
    cmpq    %r12, %r10
    jge     .Lhsum

.Lremainder:
    vmovsd  (%r15,%r10,8), %xmm2          # x[j]
    vmovsd  (%r13,%r10,8), %xmm3          # A[i][j]
    vmulsd  %xmm0, %xmm3, %xmm3           # alpha * A
    vmulsd  %xmm2, %xmm3, %xmm3           # * x
    vaddsd  %xmm3, %xmm5, %xmm5           # accumulate into low lane of sumA_vec

    vmovsd  (%r14,%r10,8), %xmm3          # B[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3           # beta * B
    vmulsd  %xmm2, %xmm3, %xmm3           # * x
    vaddsd  %xmm3, %xmm6, %xmm6           # accumulate into low lane of sumB_vec

    incq    %r10
    cmpq    %r12, %r10
    jl      .Lremainder

    # Horizontal sum of vector accumulators
.Lhsum:
    # sumA_vec (ymm5) -> xmm5
    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    # sumB_vec (ymm6) -> xmm6
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6

    # y[i] = sumA + sumB
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%rbx,8)

    # Advance row pointers
    addq    %r11, %r13            # A_cur += stride
    addq    %r11, %r14            # B_cur += stride
    incq    %rbx
    jmp     .Louter

.Louter_end:
    # Clean up
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
