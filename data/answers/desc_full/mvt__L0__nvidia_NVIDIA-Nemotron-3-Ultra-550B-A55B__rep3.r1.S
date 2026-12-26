.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %r15          # r15 = n (callee-saved)
    testq   %r15, %r15
    jle     .Lend               # Guard for n <= 0 (spec says n >= 1)

    # ============================================================
    # Kernel 1: x1 += A * y_1
    # x1[i] += sum_j A[i*n + j] * y_1[j]
    # ============================================================
    movq    %rsi, %r13          # r13 = x1 base (constant)
    movq    %rcx, %r12          # r12 = y_1 base (constant)
    movq    %r9,  %r11          # r11 = A base (constant)
    xorq    %r14, %r14          # r14 = i = 0
    movq    %r11, %r10          # r10 = current row pointer (A + i*n)

.Louter_x1:
    # Accumulator for dot product (4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0

    # Vectorized inner loop over j (step 4)
    xorq    %rbx, %rbx              # rbx = j = 0
    movq    %r15, %rax
    andq    $-4, %rax               # rax = n & ~3 (vector loop limit)
    testq   %rax, %rax
    jz      .Lscalar_x1

.Lvec_x1:
    vmovupd (%r10,%rbx,8), %ymm1    # load A[i*n + j .. j+3]
    vmovupd (%r12,%rbx,8), %ymm2    # load y_1[j .. j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0 # ymm0 += ymm1 * ymm2 (A * y_1)
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jne     .Lvec_x1

.Lscalar_x1:
    # Remainder loop (n % 4)
    cmpq    %r15, %rbx
    jge     .Lhsum_x1
.Lrem_x1:
    movsd   (%r10,%rbx,8), %xmm1    # A[i*n + j]
    mulsd   (%r12,%rbx,8), %xmm1    # * y_1[j]
    addsd   %xmm1, %xmm0            # accumulate in low lane of xmm0
    incq    %rbx
    cmpq    %r15, %rbx
    jne     .Lrem_x1

.Lhsum_x1:
    # Horizontal sum of ymm0 (4 doubles) -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # hadd: [a+b, c+d] -> [a+b+c+d, a+b+c+d]

    # x1[i] += sum
    addsd   (%r13,%r14,8), %xmm0    # load x1[i] and add
    movsd   %xmm0, (%r13,%r14,8)    # store back

    # Advance to next row i+1
    leaq    (%r10,%r15,8), %r10     # r10 += n*8 (next row of A)
    incq    %r14                    # i++
    cmpq    %r15, %r14
    jne     .Louter_x1

    # ============================================================
    # Kernel 2: x2 += A^T * y_2
    # x2[i] += sum_j A[j*n + i] * y_2[j]
    # Iterate j outer, i inner: x2[:] += y_2[j] * A[j, :]
    # ============================================================
    movq    %rdx, %r13          # r13 = x2 base (constant)
    movq    %r8,  %r12          # r12 = y_2 base (constant)
    # r11 still holds A base
    xorq    %r14, %r14          # r14 = j = 0
    movq    %r11, %r10          # r10 = current row pointer (A + j*n)

.Louter_x2:
    # Broadcast y_2[j] to all 4 lanes of ymm0
    vbroadcastsd (%r12,%r14,8), %ymm0

    # Vectorized inner loop over i (step 4)
    xorq    %rbx, %rbx              # rbx = i = 0
    movq    %r15, %rax
    andq    $-4, %rax               # rax = n & ~3
    testq   %rax, %rax
    jz      .Lscalar_x2

.Lvec_x2:
    vmovupd (%r10,%rbx,8), %ymm1    # load A[j*n + i .. i+3] (row j)
    vmovupd (%r13,%rbx,8), %ymm2    # load x2[i .. i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2 # ymm2 += ymm0 * ymm1 (y_2[j] * A_row)
    vmovupd %ymm2, (%r13,%rbx,8)    # store x2[i .. i+3]
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jne     .Lvec_x2

.Lscalar_x2:
    # Remainder loop
    cmpq    %r15, %rbx
    jge     .Lnext_j
.Lrem_x2:
    movsd   (%r10,%rbx,8), %xmm1    # A[j*n + i]
    mulsd   %xmm0, %xmm1            # * y_2[j] (xmm0 holds broadcast value)
    addsd   (%r13,%rbx,8), %xmm1    # + x2[i]
    movsd   %xmm1, (%r13,%rbx,8)    # store
    incq    %rbx
    cmpq    %r15, %rbx
    jne     .Lrem_x2

.Lnext_j:
    # Advance to next row j+1
    leaq    (%r10,%r15,8), %r10     # r10 += n*8
    incq    %r14                    # j++
    cmpq    %r15, %r14
    jne     .Louter_x2

    # Clean up upper YMM state for legacy code
    vzeroupper

.Lend:
    # Epilogue: restore registers in reverse order
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
