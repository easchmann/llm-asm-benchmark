.text
.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers and set up frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment (System V AMD64 calling convention):
    # RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
    movq    %rdi, %rbx        # RBX = n (callee-saved)
    movq    %rsi, %r12        # R12 = x1
    movq    %rdx, %r13        # R13 = x2
    movq    %rcx, %r14        # R14 = y_1
    movq    %r8,  %r15        # R15 = y_2
    movq    %r9,  %r10        # R10 = A (base address)

    # Compute row_stride = n * 8 (bytes per row)
    movq    %rbx, %r11
    salq    $3, %r11          # R11 = row_stride

    # Compute n_vec = n & ~3 (largest multiple of 4 <= n)
    movq    %rbx, %r9
    andq    $-4, %r9          # R9 = n_vec

    ############################################################
    # Part 1: x1 += A * y_1  (row-wise dot products)
    ############################################################
    xorq    %rdi, %rdi        # RDI = i = 0
    movq    %r10, %rsi        # RSI = row_ptr = A

.L_x1_outer:
    cmpq    %rbx, %rdi
    jge     .L_x1_done

    vxorpd  %ymm0, %ymm0, %ymm0       # YMM0 = vector accumulator (4 doubles)

    xorq    %r8, %r8        # R8 = j = 0

.L_x1_vec_loop:
    cmpq    %r9, %r8
    jge     .L_x1_vec_done

    vmovupd (%r14,%r8,8), %ymm1       # load 4 elements of y_1
    vmovupd (%rsi,%r8,8), %ymm2       # load 4 elements of A[row_ptr + j]
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = y_1 * A_row
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate

    addq    $4, %r8
    jmp     .L_x1_vec_loop

.L_x1_vec_done:
    # Horizontal reduction of YMM0 to scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # add low and high 128 bits
    vhaddpd %xmm0, %xmm0, %xmm0       # pairwise add: [a+b, c+d, a+b, c+d]
    vhaddpd %xmm0, %xmm0, %xmm0       # final sum in xmm0[0]

    # Scalar remainder loop for j = n_vec .. n-1
.L_x1_scalar_loop:
    cmpq    %rbx, %r8
    jge     .L_x1_scalar_done

    movsd   (%r14,%r8,8), %xmm1       # y_1[j]
    mulsd   (%rsi,%r8,8), %xmm1       # *= A[row_ptr + j]
    addsd   %xmm1, %xmm0              # accumulate

    addq    $1, %r8
    jmp     .L_x1_scalar_loop

.L_x1_scalar_done:
    # Add accumulated sum to x1[i] and store
    addsd   (%r12,%rdi,8), %xmm0      # x1[i] += sum
    movsd   %xmm0, (%r12,%rdi,8)      # store back

    # Advance to next row
    addq    %r11, %rsi                # row_ptr += row_stride
    addq    $1, %rdi                  # i++
    jmp     .L_x1_outer

.L_x1_done:

    ############################################################
    # Part 2: x2 += A^T * y_2  (transformed to row-wise scaled add)
    ############################################################
    movq    %r10, %rsi        # RSI = row_ptr = A
    xorq    %rdi, %rdi        # RDI = j = 0

.L_x2_outer:
    cmpq    %rbx, %rdi
    jge     .L_x2_done

    # Broadcast y_2[j] to all lanes of YMM4
    vbroadcastsd (%r15,%rdi,8), %ymm4
    # Keep a scalar copy in XMM5 for remainder loop
    vmovsd  %xmm4, %xmm5

    xorq    %r8, %r8        # R8 = i = 0

.L_x2_vec_loop:
    cmpq    %r9, %r8
    jge     .L_x2_vec_done

    vmovupd (%r13,%r8,8), %ymm0       # load 4 elements of x2
    vmovupd (%rsi,%r8,8), %ymm1       # load 4 elements of A[row_ptr + i]
    vmulpd  %ymm4, %ymm1, %ymm1       # scale by y_2[j]
    vaddpd  %ymm1, %ymm0, %ymm0       # x2 += scaled row
    vmovupd %ymm0, (%r13,%r8,8)       # store back to x2

    addq    $4, %r8
    jmp     .L_x2_vec_loop

.L_x2_vec_done:
    # Scalar remainder loop for i = n_vec .. n-1
.L_x2_scalar_loop:
    cmpq    %rbx, %r8
    jge     .L_x2_scalar_done

    movsd   (%r13,%r8,8), %xmm0       # x2[i]
    movsd   (%rsi,%r8,8), %xmm1       # A[row_ptr + i]
    mulsd   %xmm5, %xmm1              # *= y_2[j]
    addsd   %xmm1, %xmm0              # accumulate
    movsd   %xmm0, (%r13,%r8,8)       # store back

    addq    $1, %r8
    jmp     .L_x2_scalar_loop

.L_x2_scalar_done:
    # Advance to next row
    addq    %r11, %rsi                # row_ptr += row_stride
    addq    $1, %rdi                  # j++
    jmp     .L_x2_outer

.L_x2_done:

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
