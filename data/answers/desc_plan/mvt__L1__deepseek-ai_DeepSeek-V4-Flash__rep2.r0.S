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
    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbp          # A

    # n*8 in a temporary for stride computations
    movq    %rbx, %rax
    shlq    $3, %rax            # rax = n*8 (bytes per row)

    # Save n*8 in a callee-saved register for reuse
    pushq   %rax                # will pop later or use r8? We'll use r8 for now, but need to preserve r8? r8 is caller-saved, fine.
    # Actually, let's use r8 as n*8 (it's caller-saved, okay to clobber)
    movq    %rax, %r8

    # ---------------- Loop 1: x1[i] += sum_j A[i][j]*y_1[j] ----------------
    xorl    %ecx, %ecx          # i = 0 (outer loop counter)
.L1_outer:
    cmpq    %rbx, %rcx
    jge     .L1_done           # if i >= n, done

    # Compute row pointer: A + i*n*8 = rbp + i*r8
    movq    %rcx, %rax
    imulq   %r8, %rax          # i*n*8
    leaq    (%rbp,%rax), %rdx  # rdx = &A[i][0]

    # Initialize vector accumulator to 0
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = 0.0

    # Inner loop vectorized (j = 0..n4-1, step 4)
    movq    %rbx, %rsi          # rsi = n
    andq    $-4, %rsi           # rsi = n & ~3 = n4
    xorl    %edi, %edi          # j = 0

.L1_inner_vec:
    cmpq    %rsi, %rdi
    jge     .L1_inner_tail_prep # if j >= n4, exit vector loop

    # Load 4 doubles from A[i][j]
    vmovupd (%rdx,%rdi,8), %ymm1

    # Load 4 doubles from y_1[j]
    vmovupd (%r14,%rdi,8), %ymm2

    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rdi
    jmp     .L1_inner_vec

.L1_inner_tail_prep:
    # Horizontal sum of ymm0 -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low+high
    vpshufd $0x4e, %xmm0, %xmm1     # swap low/high 64-bit halves
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = sum of all 4 (scalar in low)

    # Tail scalar loop: j = n4 .. n-1
    movq    %rsi, %rdi          # j = n4
.L1_inner_scalar:
    cmpq    %rbx, %rdi
    jge     .L1_inner_scalar_end

    # scalar_sum += A[i][j] * y_1[j]
    movsd   (%rdx,%rdi,8), %xmm1    # A[i][j]
    mulsd   (%r14,%rdi,8), %xmm1    # * y_1[j]
    addsd   %xmm1, %xmm0            # accumulate

    incq    %rdi
    jmp     .L1_inner_scalar

.L1_inner_scalar_end:
    # Now xmm0 = scalar_sum. Add to x1[i]
    movsd   (%r12,%rcx,8), %xmm1    # x1[i] (old)
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rcx,8)    # store back

    # Increment i
    incq    %rcx
    jmp     .L1_outer

.L1_done:

    # ---------------- Loop 2: x2[i] += sum_j A[j][i]*y_2[j] ----------------
    xorl    %ecx, %ecx          # i = 0 (outer loop counter)
.L2_outer:
    cmpq    %rbx, %rcx
    jge     .L2_done           # if i >= n, done

    # Initialize scalar accumulator to 0
    vxorps  %xmm0, %xmm0, %xmm0

    # Inner loop unrolled by 4 (scalar, column access)
    movq    %rbx, %rsi          # rsi = n
    andq    $-4, %rsi           # n4 = n & ~3
    xorl    %edi, %edi          # j = 0

.L2_inner_unroll:
    cmpq    %rsi, %rdi
    jge     .L2_inner_tail_prep

    # Compute address of A[j][i] = A + (j*n + i)*8 = A + j*n*8 + i*8
    # Since i is constant, we compute offset = i*8 + j*n*8
    # We'll compute each in a loop

    # j = edi (as 64-bit)
    movq    %rdi, %rax
    imulq   %r8, %rax          # j * n * 8
    addq    %rcx, %rax         # + i
    shlq    $3, %rax           # *8
    leaq    (%rbp,%rax), %rdx  # rdx = address of A[j][i]

    # A[j][i] * y_2[j]
    movsd   (%rdx), %xmm1
    mulsd   (%r15,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0

    # j+1
    movq    %rdi, %rax
    incq    %rax
    imulq   %r8, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %rdx
    movsd   (%rdx), %xmm1
    mulsd   (%r15,%rax,8), %xmm1   # careful: use (j+1)*8 for y_2
    # Actually, we need y_2[j+1] – easier to compute index
    # Let's just recompute properly:
    movq    %rdi, %rax
    addq    $1, %rax
    imulq   %r8, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %rdx
    movsd   (%rdx), %xmm1
    # y_2[j+1]
    movq    %rdi, %rax
    addq    $1, %rax
    imulq   $8, %rax
    mulsd   (%r15,%rax), %xmm1
    addsd   %xmm1, %xmm0

    # j+2
    movq    %rdi, %rax
    addq    $2, %rax
    imulq   %r8, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %rdx
    movsd   (%rdx), %xmm1
    movq    %rdi, %rax
    addq    $2, %rax
    imulq   $8, %rax
    mulsd   (%r15,%rax), %xmm1
    addsd   %xmm1, %xmm0

    # j+3
    movq    %rdi, %rax
    addq    $3, %rax
    imulq   %r8, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %rdx
    movsd   (%rdx), %xmm1
    movq    %rdi, %rax
    addq    $3, %rax
    imulq   $8, %rax
    mulsd   (%r15,%rax), %xmm1
    addsd   %xmm1, %xmm0

    addq    $4, %rdi
    jmp     .L2_inner_unroll

.L2_inner_tail_prep:
    # Tail scalar loop
.L2_inner_tail:
    cmpq    %rbx, %rdi
    jge     .L2_inner_tail_end

    movq    %rdi, %rax
    imulq   %r8, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %rdx
    movsd   (%rdx), %xmm1
    mulsd   (%r15,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdi
    jmp     .L2_inner_tail

.L2_inner_tail_end:
    # scalar_sum in xmm0. Add to x2[i]
    movsd   (%r13,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rcx,8)

    incq    %rcx
    jmp     .L2_outer

.L2_done:

    # Restore callee-saved registers
    popq    %rax                # pop the saved n*8 (unused now)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret
    .size mvt, .-mvt
