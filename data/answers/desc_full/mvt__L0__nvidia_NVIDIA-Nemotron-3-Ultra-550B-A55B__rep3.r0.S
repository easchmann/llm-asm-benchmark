.globl mvt
.type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    movq    %rdi, %r15          # r15 = n
    testq   %r15, %r15
    jle     .Lend               # n >= 1 per spec, but safe guard

    # ============================================================
    # First kernel: x1 += A * y_1
    # ============================================================
    movq    %rsi, %r13          # r13 = x1 base
    movq    %rcx, %r12          # r12 = y_1 base
    movq    %r9,  %r11          # r11 = A base
    xorq    %r14, %r14          # r14 = i = 0
    movq    %r11, %r10          # r10 = current row pointer (A + i*n)

.Louter_x1:
    # Initialize accumulator for dot product
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0 (accumulator)

    # Vectorized inner loop over j (step 4)
    xorq    %rbx, %rbx              # rbx = j = 0
    movq    %r15, %rax
    andq    $-4, %rax               # rax = n & ~3 (vector loop limit)
    testq   %rax, %rax
    jz      .Lscalar_x1

.Lvec_x1:
    vmovupd (%r10,%rbx,8), %ymm1    # load A[i*n + j .. j+3]
    vmovupd (%r12,%rbx,8), %ymm2    # load y_1[j .. j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0 # acc += A * y_1
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jne     .Lvec_x1

    # Horizontal sum of ymm0 (4 doubles) -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsp)           # spill to stack
    movsd   (%rsp), %xmm0           # reload to xmm0 (scalar)

.Lscalar_x1:
    # Remainder loop (n % 4)
    cmpq    %r15, %rbx
    jge     .Lstore_x1
.Lrem_x1:
    movsd   (%r10,%rbx,8), %xmm1    # A[i*n + j]
    mulsd   (%r12,%rbx,8), %xmm1    # * y_1[j]
    addsd   %xmm1, %xmm0            # accumulate
    incq    %rbx
    cmpq    %r15, %rbx
    jne     .Lrem_x1

.Lstore_x1:
    addsd   (%r13,%r14,8), %xmm0    # x1[i] += sum
    movsd   %xmm0, (%r13,%r14,8)    # store back

    # Next row
    addq    $8, %r13                # x1 pointer += 8 (next element)
    leaq    (%r10,%r15,8), %r10     # row pointer += n*8 (next row)
    incq    %r14
    cmpq    %r15, %r14
    jne     .Louter_x1

    # ============================================================
    # Second kernel: x2 += A^T * y_2  (computed as x2 += sum_j y_2[j] * A[j,:])
    # ============================================================
    movq    %rdx, %r13          # r13 = x2 base
    movq    %r8,  %r12          # r12 = y_2 base
    movq    %r9,  %r11          # r11 = A base
    xorq    %r14, %r14          # r14 = j = 0
    movq    %r11, %r10          # r10 = current row pointer (A + j*n)

.Louter_x2:
    # Broadcast y_2[j] to all lanes of ymm0
    vbroadcastsd (%r12,%r14,8), %ymm0

    # Vectorized inner loop over i (step 4)
    xorq    %rbx, %rbx              # rbx = i = 0
    movq    %r15, %rax
    andq    $-4, %rax               # rax = n & ~3
    testq   %rax, %rax
    jz      .Lscalar_x2

.Lvec_x2:
    vmovupd (%r10,%rbx,8), %ymm1    # load A[j*n + i .. i+3]
    vmovupd (%r13,%rbx,8), %ymm2    # load x2[i .. i+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2 # x2 += y_2[j] * A_row
    vmovupd %ymm2, (%r13,%rbx,8)    # store back
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jne     .Lvec_x2

.Lscalar_x2:
    # Remainder loop
    cmpq    %r15, %rbx
    jge     .Lnext_j
.Lrem_x2:
    movsd   (%r10,%rbx,8), %xmm1    # A[j*n + i]
    mulsd   %xmm0, %xmm1            # * y_2[j] (xmm0 holds broadcast low 64)
    addsd   (%r13,%rbx,8), %xmm1    # + x2[i]
    movsd   %xmm1, (%r13,%rbx,8)    # store
    incq    %rbx
    cmpq    %r15, %rbx
    jne     .Lrem_x2

.Lnext_j:
    # Next row of A (next j)
    leaq    (%r10,%r15,8), %r10     # row pointer += n*8
    incq    %r14
    cmpq    %r15, %r14
    jne     .Louter_x2

    # Cleanup
    vzeroupper

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
