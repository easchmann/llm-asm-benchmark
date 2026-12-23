.section .text
.globl syrk
.type syrk, @function

syrk:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = m
    movq    %rdx, %r14        # r14 = C (base)
    movq    %rcx, %r15        # r15 = A (base)

    # Compute strides in bytes
    leaq    (%r13,%r13,3), %r10   # r10 = m * 8 (stride_A)
    leaq    (%r12,%r12,3), %r11   # r11 = n * 8 (stride_C)

    # Broadcast alpha and beta to vectors (also keep scalars in xmm0, xmm1)
    vbroadcastsd  %xmm0, %ymm0    # ymm0 = alpha (vector)
    vbroadcastsd  %xmm1, %ymm1    # ymm1 = beta (vector)

    # Initialize outer loop pointers
    movq    %r15, %r8         # r8 = A_i (current row of A)
    movq    %r14, %r9         # r9 = C_i (current row of C)
    xorq    %rbx, %rbx        # rbx = i = 0

.outer_loop:
    # Initialize inner loop
    xorq    %rbp, %rbp        # rbp = j = 0
    movq    %r15, %rdx        # rdx = A_j (row j of A, starts at A)
    movq    %r9, %rcx         # rcx = C_ij (pointer to C[i][j], starts at C_i)

.inner_loop:
    # ------------------------------------------------------------
    # Dot product of row i (r8) and row j (rdx) of A, length m (r13)
    # ------------------------------------------------------------
    movq    %r13, %rax        # rax = remaining k counter (m)
    vxorpd  %ymm2, %ymm2, %ymm2       # ymm2 = vector accumulator (zero)
    vxorpd  %xmm6, %xmm6, %xmm6       # xmm6 = scalar accumulator (zero)

    movq    %r8, %rsi         # rsi = A_i_ptr
    movq    %rdx, %rdi        # rdi = A_j_ptr

.vector_loop:
    cmpq    $4, %rax
    jl      .vector_done

    vmovupd (%rsi), %ymm3             # load 4 doubles from A[i][k]
    vmovupd (%rdi), %ymm4             # load 4 doubles from A[j][k]
    vmulpd  %ymm4, %ymm3, %ymm3       # multiply
    vaddpd  %ymm3, %ymm2, %ymm2       # accumulate

    addq    $32, %rsi                 # advance pointers by 4*8 bytes
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .vector_loop

.vector_done:
    # Horizontal reduction of ymm2 (4 doubles -> 1 double)
    vextractf128 $1, %ymm2, %xmm3     # xmm3 = high 128 bits of ymm2
    vaddpd  %xmm3, %xmm2, %xmm2       # add low and high 128 bits
    vhaddpd %xmm2, %xmm2, %xmm2       # horizontal add the two doubles
    vmovsd  %xmm2, %xmm3              # xmm3 = sum of 4 elements
    vaddsd  %xmm3, %xmm6, %xmm6       # add to scalar accumulator

.rem_loop:
    testq   %rax, %rax
    jz      .rem_done

    vmovsd  (%rsi), %xmm3             # load A[i][k]
    vmovsd  (%rdi), %xmm4             # load A[j][k]
    vmulsd  %xmm4, %xmm3, %xmm3       # multiply
    vaddsd  %xmm3, %xmm6, %xmm6       # accumulate

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jmp     .rem_loop

.rem_done:
    # ------------------------------------------------------------
    # Update C[i][j] = beta * C[i][j] + alpha * dot
    # dot product is in xmm6
    # ------------------------------------------------------------
    vmovsd  (%rcx), %xmm3             # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3       # * beta (xmm1 = beta scalar)
    vmulsd  %xmm0, %xmm6, %xmm4       # dot * alpha (xmm0 = alpha scalar)
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)             # store back to C[i][j]

    # Advance inner loop
    addq    %r10, %rdx                # A_j += stride_A
    addq    $8, %rcx                  # C_ij += 8 (next column)
    incq    %rbp                      # j++
    cmpq    %rbx, %rbp                # compare j with i
    jle     .inner_loop               # if j <= i, continue

    # Advance outer loop
    addq    %r10, %r8                 # A_i += stride_A
    addq    %r11, %r9                 # C_i += stride_C
    incq    %rbx                      # i++
    cmpq    %r12, %rbx                # compare i with n
    jl      .outer_loop               # if i < n, continue

# Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
