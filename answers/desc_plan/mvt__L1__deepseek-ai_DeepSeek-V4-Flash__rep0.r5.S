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

    # Save arguments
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

    # Compute row pointer: A + row*n*8
    movq    %rax, %rcx
    imulq   %rbx, %rcx          # rcx = row*n
    leaq    (%rdx, %rcx, 8), %r8  # r8 = A[row*n*8]

    # Initialize vector accumulator
    vxorpd  %ymm1, %ymm1, %ymm1 # sum = 0

    # Vector loop: process floor(n/4)*4 elements
    movq    %rbx, %r9
    shrq    $2, %r9             # r9 = n/4
    xorq    %rcx, %rcx          # j = 0

.Lrow_vector_loop:
    cmpq    %r9, %rcx
    jge     .Lrow_vector_done

    # Load 4 A values (consecutive doubles)
    vmovupd (%r8, %rcx, 8), %ymm3    # A[row*n + 4*rcx .. +3]
    # Load 4 y_1 values
    vmovupd (%r14, %rcx, 8), %ymm4   # y_1[4*rcx .. +3]

    # FMA: ymm1 += A * y_1
    vfmadd231pd %ymm4, %ymm3, %ymm1

    incq    %rcx
    jmp     .Lrow_vector_loop

.Lrow_vector_done:
    # Horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    movsd   %xmm1, %xmm0        # add to initial x1[row]

    # Process remainder (n % 4)
    movq    %rbx, %rcx
    andq    $3, %rcx            # remainder count
    jz      .Lrow_store

    movq    %rbx, %r10
    subq    %rcx, %r10          # r10 = n - (n%4) = start index for remainder
    leaq    (%r8, %r10, 8), %r11 # A pointer for remainder

.Lrow_rem_loop:
    cmpq    %rbx, %r10
    jge     .Lrow_store

    movsd   (%r11), %xmm3       # A[row*n + r10]
    movsd   (%r14, %r10, 8), %xmm4  # y_1[r10]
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
    shrq    $2, %r9             # r9 = n/4
    xorq    %rcx, %rcx          # j = 0 (in units of 4)

.Lcol_vector_loop:
    cmpq    %r9, %rcx
    jge     .Lcol_vector_done

    # Load 4 consecutive y_2 values
    vmovupd (%r15, %rcx, 8), %ymm4   # y_2[4*rcx .. 4*rcx+3]
    
    # Load 4 A values from column (strided)
    movq    %rcx, %r10
    shlq    $2, %r10            # r10 = 4*rcx (row index)
    
    # Compute stride n*8
    movq    %rbx, %r11
    shlq    $3, %r11            # r11 = n*8 (stride in bytes)
    
    # Address of A[(4*rcx)*n + col]
    movq    %r10, %rax          # temporary
    imulq   %rbx, %rax          # rax = (4*rcx)*n
    leaq    (%r8, %rax, 8), %rax # address of A[(4*rcx)*n+col]
    
    # Load 4 different scalar values
    movsd   (%rax), %xmm2        # A[(4*rcx)*n+col]
    addq    %r11, %rax           # move to next row
    movsd   (%rax), %xmm3        # A[(4*rcx+1)*n+col]
    addq    %r11, %rax
    movsd   (%rax), %xmm5        # A[(4*rcx+2)*n+col]
    addq    %r11, %rax
    movsd   (%rax), %xmm6        # A[(4*rcx+3)*n+col]
    
    # Combine into a YMM register
    vunpcklpd %xmm3, %xmm2, %xmm2  # xmm2 = [A0, A1]
    vunpcklpd %xmm6, %xmm5, %xmm3  # xmm3 = [A2, A3]
    vinsertf128 $1, %xmm3, %ymm2, %ymm3  # ymm3 = [A0,A1,A2,A3]
    
    # FMA: ymm1 += A_elements * y_2
    vfmadd231pd %ymm4, %ymm3, %ymm1

    incq    %rcx                # advance by 4 elements
    jmp     .Lcol_vector_loop

.Lcol_vector_done:
    # Horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    movsd   %xmm1, %xmm0        # add to initial x2[col]

    # Scalar remainder (n % 4)
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lcol_store

    movq    %rbx, %r10
    subq    %rcx, %r10          # r10 = n - (n%4) = start index for remainder

.Lcol_rem_loop:
    cmpq    %rbx, %r10
    jge     .Lcol_store

    # Compute address: A + (r10*n + col)*8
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

    # Advance to next column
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
