    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack

    # Save n and pointers to callee-saved registers
    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r14          # r14 = y_1
    movq    %r8,  %r15          # r15 = y_2
    movq    %r9,  (%rsp)        # store A pointer on stack

    # Part A: Row-wise x1 update
    movq    %r12, %rsi          # rsi = x1 pointer (current row)
    movq    (%rsp), %rdx        # rdx = A pointer

    xorq    %rax, %rax          # row counter = 0
.Lrow_outer:
    cmpq    %rbx, %rax
    jge     .Lrow_outer_done

    # Load initial x1[row] into xmm0
    movsd   (%rsi), %xmm0

    # Compute row pointer: A + row*n
    movq    %rax, %rcx
    imulq   %rbx, %rcx          # rcx = row*n
    leaq    (%rdx, %rcx, 8), %r8  # r8 = A[row*n]

    # Initialize vector accumulators
    vxorpd  %ymm1, %ymm1, %ymm1 # sum1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2 # sum2 = 0

    # Determine number of vector iterations (n/4)
    movq    %rbx, %r9
    shrq    $2, %r9             # r9 = n/4 (floor)
    xorq    %rcx, %rcx          # j = 0

.Lrow_vector_loop:
    cmpq    %r9, %rcx
    jge     .Lrow_vector_done

    # Load 4 A values
    vmovupd (%r8, %rcx, 32), %ymm3
    # Load 4 y_1 values
    vmovupd (%r14, %rcx, 32), %ymm4

    # FMA: ymm1 += A * y_1
    vfmadd231pd %ymm4, %ymm3, %ymm1

    # Loop unroll: process another 4 elements
    # (numbers address j+4)
    vmovupd 32(%r8, %rcx, 32), %ymm5
    vmovupd 32(%r14, %rcx, 32), %ymm6
    vfmadd231pd %ymm6, %ymm5, %ymm2

    addq    $2, %rcx            # advance by 8 elements
    jmp     .Lrow_vector_loop

.Lrow_vector_done:
    # Combine two accumulators
    vaddpd  %ymm2, %ymm1, %ymm1

    # Horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0        # add to initial x1[row]

    # Process remainder (n % 4)
    movq    %rbx, %rcx
    andq    $3, %rcx            # remainder count
    jz      .Lrow_store

    # Scalar remainder loop
    movq    %r9, %r10
    shlq    $2, %r10            # r10 = 4*floor(n/4)
    leaq    (%r8, %r10, 8), %r11 # advance A pointer

.Lrow_rem_loop:
    cmpq    %rbx, %r10
    jge     .Lrow_store

    movsd   (%r11), %xmm3
    movsd   (%r14, %r10, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0

    addq    $8, %r11
    incq    %r10
    jmp     .Lrow_rem_loop

.Lrow_store:
    movsd   %xmm0, (%rsi)       # store to x1[row]

    # Advance to next row
    addq    $8, %rsi
    incq    %rax
    jmp     .Lrow_outer

.Lrow_outer_done:

    # Part B: Column-wise x2 update
    movq    %r13, %rsi          # rsi = x2 pointer (current column)
    movq    (%rsp), %rdx        # rdx = A pointer

    xorq    %rax, %rax          # column counter = 0
.Lcol_outer:
    cmpq    %rbx, %rax
    jge     .Lcol_outer_done

    # Load initial x2[col] into xmm0
    movsd   (%rsi), %xmm0

    # Column base pointer (start of column): A + col
    leaq    (%rdx, %rax, 8), %r8   # r8 = A + col*8

    # Initialize vector accumulator
    vxorpd  %ymm1, %ymm1, %ymm1

    # Vector length (n/4)
    movq    %rbx, %r9
    shrq    $2, %r9              # r9 = n/4
    xorq    %rcx, %rcx           # j = 0

.Lcol_vector_loop:
    cmpq    %r9, %rcx
    jge     .Lcol_vector_done

    # Load 4 A elements from strided column (stride = n*8)
    # We'll build a vector from 4 scalar loads
    movq    %rcx, %r10
    imulq   %rbx, %r10           # r10 = j*n
    leaq    (%r8, %r10, 8), %r11 # address of A[j*n+col]

    vmovsd  (%r11), %xmm2
    addq    %rbx, %r11
    vmovsd  (%r11), %xmm3
    addq    %rbx, %r11
    vmovsd  (%r11), %xmm4
    addq    %rbx, %r11
    vmovsd  (%r11), %xmm5

    # Insert into YMM (using vinsertf128 for simplicity)
    vmovsd  %xmm2, %xmm2, %xmm2
    vmovsd  %xmm3, %xmm3, %xmm3
    vmovsd  %xmm4, %xmm4, %xmm4
    vmovsd  %xmm5, %xmm5, %xmm5
    vpinsrq $0, %xmm2, %ymm2, %ymm3
    vpinsrq $1, %xmm3, %ymm3, %ymm3
    vpinsrq $2, %xmm4, %ymm3, %ymm3
    vpinsrq $3, %xmm5, %ymm3, %ymm3

    # Load 4 y_2 values (contiguous)
    vmovupd (%r15, %rcx, 32), %ymm4

    # FMA
    vfmadd231pd %ymm4, %ymm3, %ymm1

    incq    %rcx
    jmp     .Lcol_vector_loop

.Lcol_vector_done:
    # Horizontal sum
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0

    # Scalar remainder (n % 4)
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lcol_store

    movq    %r9, %r10
    shlq    $2, %r10            # r10 = 4*floor(n/4)

.Lcol_rem_loop:
    cmpq    %rbx, %r10
    jge     .Lcol_store

    # Compute address: A + (j*n + col)*8
    movq    %r10, %r11
    imulq   %rbx, %r11
    leaq    (%r8, %r11, 8), %r11

    movsd   (%r11), %xmm3
    movsd   (%r15, %r10, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0

    incq    %r10
    jmp     .Lcol_rem_loop

.Lcol_store:
    movsd   %xmm0, (%rsi)       # store to x2[col]

    # Advance to next column pointer in A (move to next column)
    # For column loop, we advance by 8 bytes to next column base (new column)
    addq    $8, %rsi            # x2 pointer
    incq    %rax                # column counter
    jmp     .Lcol_outer

.Lcol_outer_done:

    # Epilogue
    addq    $8, %rsp            # remove stored A pointer
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size mvt, .-mvt
