.section .text
.globl atax
.type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r14        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r11        # x
    movq    %r8,  %r10        # y
    # r9 is tmp

    # ---------------------------------------------------------
    # Step 1: tmp = A * x   (tmp length m)
    # ---------------------------------------------------------
    movq    %r12, %r15        # row_base = A
    xorq    %rdi, %rdi        # i = 0

.Loop_i1:
    cmpq    %rdi, %r14
    jge     .Step2

    # n4 = n & ~3
    movq    %r13, %rbx
    andq    $-4, %rbx         # rbx = n4

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar accumulator (low 64 bits)
    xorq    %rsi, %rsi        # j = 0

.Loop_j1_vec:
    cmpq    %rsi, %rbx
    jge     .Loop_j1_scalar

    vmovupd (%r15,%rsi,8), %ymm1      # load A[i][j..j+3]
    vmovupd (%r11,%rsi,8), %ymm2      # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1       # multiply
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %rsi
    jmp     .Loop_j1_vec

.Loop_j1_scalar:
    cmpq    %rsi, %r13
    jge     .Hsum1

    movsd   (%r15,%rsi,8), %xmm4      # A[i][j]
    mulsd   (%r11,%rsi,8), %xmm4      # * x[j]
    addsd   %xmm4, %xmm3              # scalar sum
    incq    %rsi
    jmp     .Loop_j1_scalar

.Hsum1:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low -> [a0+a2, a1+a3]
    vpermilpd $0x1, %xmm0, %xmm1      # swap the two doubles: [a1+a3, a0+a2]
    vaddpd  %xmm1, %xmm0, %xmm0       # now low 64 bits = sum of all 4
    vaddsd  %xmm3, %xmm0, %xmm0       # add scalar remainder
    vmovsd  %xmm0, (%r9,%rdi,8)       # tmp[i] = sum

    # Next row
    leaq    (%r15,%r13,8), %r15       # row_base += n*8
    incq    %rdi
    jmp     .Loop_i1

# ---------------------------------------------------------
# Step 2: y = A^T * tmp   (y length n)
# ---------------------------------------------------------
.Step2:
    # Zero y (vectorized)
    movq    %r13, %rbx
    andq    $-4, %rbx         # n4
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi

.Zero_y_vec:
    cmpq    %rsi, %rbx
    jge     .Zero_y_scalar
    vmovupd %ymm0, (%r10,%rsi,8)
    addq    $4, %rsi
    jmp     .Zero_y_vec

.Zero_y_scalar:
    cmpq    %rsi, %r13
    jge     .Outer_loop2
    vmovq   %xmm0, (%r10,%rsi,8)   # store zero
    incq    %rsi
    jmp     .Zero_y_scalar

.Outer_loop2:
    movq    %r12, %r15        # row_base = A
    xorq    %rdi, %rdi        # i = 0

.Loop_i2:
    cmpq    %rdi, %r14
    jge     .Done

    vbroadcastsd (%r9,%rdi,8), %ymm4   # broadcast tmp[i]
    xorq    %rsi, %rsi
    movq    %r13, %rbx
    andq    $-4, %rbx         # n4

.Loop_j2_vec:
    cmpq    %rsi, %rbx
    jge     .Loop_j2_scalar

    vmovupd (%r15,%rsi,8), %ymm1      # load A[i][j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1       # * tmp[i]
    vaddpd  (%r10,%rsi,8), %ymm1, %ymm1  # + y[j..j+3]
    vmovupd %ymm1, (%r10,%rsi,8)      # store
    addq    $4, %rsi
    jmp     .Loop_j2_vec

.Loop_j2_scalar:
    cmpq    %rsi, %r13
    jge     .Next_row2

    movsd   (%r15,%rsi,8), %xmm1      # A[i][j]
    mulsd   (%r9,%rdi,8), %xmm1       # * tmp[i]
    addsd   (%r10,%rsi,8), %xmm1      # + y[j]
    movsd   %xmm1, (%r10,%rsi,8)      # store
    incq    %rsi
    jmp     .Loop_j2_scalar

.Next_row2:
    leaq    (%r15,%r13,8), %r15       # row_base += n*8
    incq    %rdi
    jmp     .Loop_i2

.Done:
    vzeroupper

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
