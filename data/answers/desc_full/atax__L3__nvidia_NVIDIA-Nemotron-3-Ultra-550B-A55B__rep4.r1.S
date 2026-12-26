# atax.S - AVX2 implementation of y = A^T * (A * x)
# System V AMD64 ABI, GNU assembler AT&T syntax

.section .text
.globl atax
.type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers (System V):
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    movq    %rsi, %rbx        # rbx = n (columns)
    movq    %rdi, %r12        # r12 = m (rows)
    movq    %rdx, %r14        # r14 = A (base)
    movq    %rcx, %r15        # r15 = x (base)
    # r8 = y, r9 = tmp are already in registers

    # Precompute constants
    movq    %rbx, %r11        # r11 = n
    shlq    $3, %r11          # r11 = n * 8 (row stride in bytes)
    movq    %rbx, %r13
    shrq    $2, %r13          # r13 = n / 4 (vector loop count)

    # ---------------------------------------------------------
    # First multiplication: tmp = A * x  (tmp size m)
    # ---------------------------------------------------------
    xorq    %rax, %rax        # i = 0
    movq    %r14, %r10        # r10 = current row pointer (A)

.Lrow_loop1:
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0

    movq    %r15, %rsi        # rsi = x pointer
    movq    %r10, %rdi        # rdi = A row pointer
    movq    %r13, %rcx        # rcx = vector loop count (n/4)

    testq   %rcx, %rcx
    jz      .Lremainder1

.Lvec_loop1:
    vmovupd (%rdi), %ymm1                 # load 4 doubles from A
    vmovupd (%rsi), %ymm2                 # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1           # A * x
    vaddpd  %ymm1, %ymm0, %ymm0           # accumulate
    addq    $32, %rdi                     # advance A pointer (4*8)
    addq    $32, %rsi                     # advance x pointer
    decq    %rcx
    jne     .Lvec_loop1

.Lremainder1:
    movq    %rbx, %rdx
    andq    $3, %rdx                      # rdx = n % 4
    testq   %rdx, %rdx
    jz      .Lhsum1

    # Remainder handling: accumulate into a temporary YMM register with correct lanes
    vxorpd  %ymm1, %ymm1, %ymm1           # remainder accumulator

    # Lane 0 (always present when rdx >= 1)
    vmovsd  (%rdi), %xmm4
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovq   %xmm4, %xmm1                  # place in lane 0 of ymm1
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jz      .Ladd_remainder

    # Lane 1 (rdx >= 2)
    vmovsd  (%rdi), %xmm4
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovlhps %xmm4, %xmm1, %xmm1          # place in lane 1 of ymm1 (high 64 of low 128)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jz      .Ladd_remainder

    # Lane 2 (rdx == 3)
    vmovsd  (%rdi), %xmm4
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovq   %xmm4, %xmm2                  # place in lane 2 (low 64 of high 128)
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    addq    $8, %rdi
    addq    $8, %rsi
    # decq %rdx not needed, loop ends

.Ladd_remainder:
    vaddpd  %ymm1, %ymm0, %ymm0           # add remainder products to main accumulator

.Lhsum1:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1         # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0           # add high to low -> [lane0+lane2, lane1+lane3]
    vhaddpd %xmm0, %xmm0, %xmm0           # hadd -> [sum, sum]
    # sum is in low 64 bits of xmm0

    vmovsd  %xmm0, (%r9,%rax,8)           # store tmp[i]

    # Next row
    addq    %r11, %r10                    # r10 += n*8
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lrow_loop1

    # ---------------------------------------------------------
    # Second multiplication: y = A^T * tmp  (y size n)
    # ---------------------------------------------------------
    # Initialize y to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %rdi                     # rdi = y pointer
    movq    %r13, %rcx                    # rcx = n/4
    testq   %rcx, %rcx
    jz      .Lzero_remainder

.Lzero_y_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jne     .Lzero_y_vec

.Lzero_remainder:
    movq    %rbx, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Linit_done

.Lzero_y_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rdx
    jne     .Lzero_y_scalar

.Linit_done:
    # Outer loop over rows i = 0..m-1
    xorq    %rax, %rax            # i = 0
    movq    %r14, %r10            # r10 = A row pointer

.Lrow_loop2:
    # Broadcast tmp[i] to all lanes of ymm3
    vbroadcastsd (%r9,%rax,8), %ymm3

    movq    %r8, %rdi             # rdi = y pointer
    movq    %r10, %rsi            # rsi = A row pointer
    movq    %r13, %rcx            # rcx = n/4

    testq   %rcx, %rcx
    jz      .Lremainder2

.Lvec_loop2:
    vmovupd (%rdi), %ymm4                 # load y[j:j+4]
    vmovupd (%rsi), %ymm5                 # load A[i][j:j+4]
    vmulpd  %ymm3, %ymm5, %ymm5           # A * tmp[i]
    vaddpd  %ymm5, %ymm4, %ymm4           # y += A * tmp[i]
    vmovupd %ymm4, (%rdi)                 # store y
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jne     .Lvec_loop2

.Lremainder2:
    movq    %rbx, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lnext_row2

.Lscalar_loop2:
    vmovsd  (%rdi), %xmm4                 # load y[j]
    vmovsd  (%rsi), %xmm5                 # load A[i][j]
    vmulsd  %xmm3, %xmm5, %xmm5           # multiply by tmp[i] (low lane of ymm3)
    vaddsd  %xmm5, %xmm4, %xmm4           # accumulate
    vmovsd  %xmm4, (%rdi)                 # store y[j]
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jne     .Lscalar_loop2

.Lnext_row2:
    addq    %r11, %r10            # next row of A
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lrow_loop2

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
