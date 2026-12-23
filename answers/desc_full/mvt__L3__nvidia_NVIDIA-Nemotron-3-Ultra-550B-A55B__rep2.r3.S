.section .text
.globl mvt
.type mvt, @function

mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Register assignment (System V ABI):
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    movq    %rdi, %r10            # %r10 = n
    leaq    (,%r10,8), %r11       # %r11 = stride = n * 8
    movq    %r10, %rdi
    andq    $-4, %rdi             # %rdi = vec_limit (largest multiple of 4 <= n)
    movq    %r9, %r12             # %r12 = row_ptr = A
    xorq    %rbx, %rbx            # %rbx = i (outer loop index)
    movq    %rsi, %r13            # %r13 = x1 (save)

# Loop 1: x1 += A * y_1
# For each row i: x1[i] += sum_j A[i][j] * y_1[j]
.Loop1_outer:
    cmpq    %r10, %rbx
    jge     .Loop1_done

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    xorq    %rax, %rax            # %rax = j (inner loop index)

.Loop1_inner_vec:
    cmpq    %rdi, %rax
    jae     .Loop1_inner_vec_done

    vmovupd (%r12,%rax,8), %ymm1      # load A[i][j:j+4]
    vmovupd (%rcx,%rax,8), %ymm2      # load y_1[j:j+4]
    vfmadd132pd %ymm1, %ymm2, %ymm0   # acc += A * y_1

    addq    $4, %rax
    jmp     .Loop1_inner_vec

.Loop1_inner_vec_done:
    # Horizontal sum of %ymm0 (4 doubles) -> scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0       # hadd: [a+b, c+d]
    vhaddpd %xmm0, %xmm0, %xmm0       # hadd: [a+b+c+d, ...]

    # Scalar remainder loop
    cmpq    %r10, %rax
    jge     .Loop1_store

.Loop1_scalar:
    vmovsd  (%r12,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate into low lane of xmm0
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Loop1_scalar

.Loop1_store:
    vmovsd  (%r13,%rbx,8), %xmm1      # load x1[i]
    vaddsd  %xmm0, %xmm1, %xmm1       # add sum
    vmovsd  %xmm1, (%r13,%rbx,8)      # store x1[i]

    incq    %rbx
    addq    %r11, %r12                # row_ptr += stride
    jmp     .Loop1_outer

.Loop1_done:

# Loop 2: x2 += A^T * y_2
# x2[i] += sum_j A[j][i] * y_2[j]
# Efficient approach: iterate j (rows of A), SAXPY x2[:] += y_2[j] * A[j][:]
    movq    %r9, %r12             # row_ptr = A (base)
    xorq    %rbx, %rbx            # j = 0

.Loop2_outer:
    cmpq    %r10, %rbx
    jge     .Loop2_done

    # Broadcast y_2[j] to all 4 lanes of %ymm0
    vmovsd  (%r8,%rbx,8), %xmm0   # load y_2[j]
    vbroadcastsd %xmm0, %ymm0     # broadcast to all 4 lanes (AVX)

    xorq    %rax, %rax            # i = 0 (column index)

.Loop2_inner_vec:
    cmpq    %rdi, %rax
    jae     .Loop2_inner_vec_done

    vmovupd (%r12,%rax,8), %ymm1      # load A[j][i:i+4]
    vmovupd (%rdx,%rax,8), %ymm2      # load x2[i:i+4]
    vfmadd132pd %ymm0, %ymm1, %ymm2   # x2 += y_2[j] * A[j][i:i+4]
    vmovupd %ymm2, (%rdx,%rax,8)      # store x2[i:i+4]

    addq    $4, %rax
    jmp     .Loop2_inner_vec

.Loop2_inner_vec_done:
    # Scalar remainder
    cmpq    %r10, %rax
    jge     .Loop2_outer_next

.Loop2_scalar:
    vmovsd  (%r12,%rax,8), %xmm1      # load A[j][i]
    vmulsd  %xmm0, %xmm1, %xmm1       # y_2[j] * A[j][i] (xmm0 has broadcast val in low lane)
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Loop2_scalar

.Loop2_outer_next:
    incq    %rbx
    addq    %r11, %r12                # row_ptr += stride (next row of A)
    jmp     .Loop2_outer

.Loop2_done:

# Epilogue
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
