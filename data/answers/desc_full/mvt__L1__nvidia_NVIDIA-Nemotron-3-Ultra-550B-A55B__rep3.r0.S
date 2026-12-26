.section .text
.globl mvt
.type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]   for each row i
#   x2[i] += sum_j A[j*n + i] * y_2[j]   for each column i (via row-wise update)
mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    # A is in %r9 (caller-saved, keep in %r9)

    # Precompute n*8 (bytes per row) and vector loop limit (n rounded down to multiple of 4, times 8)
    movq    %rbx, %r10
    shlq    $3, %r10            # r10 = n * 8
    movq    %rbx, %r8
    andq    $-4, %r8            # n & ~3
    shlq    $3, %r8             # r8 = (n & ~3) * 8  (vector loop byte limit)

    # ==========================================================
    # Part 1: x1 += A * y_1   (row-wise matrix-vector product)
    # ==========================================================
    movq    %r9, %r11           # row_ptr = A
    # %r12 is x1_ptr (starts at x1)
    xorq    %rax, %rax          # i = 0

outer_x1:
    vxorpd  %ymm0, %ymm0, %ymm0 # sum_vec = 0
    xorq    %rcx, %rcx          # j_offset = 0

    # Vectorized inner loop (process 4 doubles per iteration)
    cmpq    %r8, %rcx
    jge     x1_scalar_start

x1_vec_loop:
    vmovupd (%r11,%rcx), %ymm1      # load A[i][j:j+4]
    vmovupd (%r14,%rcx), %ymm2      # load y_1[j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm1     # ymm1 = A * y_1
    vaddpd  %ymm1, %ymm0, %ymm0     # sum_vec += ymm1
    addq    $32, %rcx               # advance by 4*8 bytes
    cmpq    %r8, %rcx
    jl      x1_vec_loop

x1_scalar_start:
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits hold total sum)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 4 elements

    # Scalar remainder loop
    movq    %rcx, %rdx
    shrq    $3, %rdx                # j = j_offset / 8
    cmpq    %rbx, %rdx
    jge     x1_add_to_x1

x1_scalar_loop:
    vmovsd  (%r11,%rdx,8), %xmm1    # load A[i][j]
    vmovsd  (%r14,%rdx,8), %xmm2    # load y_1[j]
    vmulsd  %xmm1, %xmm2, %xmm1     # xmm1 = A * y_1
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += xmm1
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      x1_scalar_loop

x1_add_to_x1:
    vmovsd  (%r12), %xmm1           # load x1[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # x1[i] += sum
    vmovsd  %xmm0, (%r12)           # store back

    # Advance to next row
    addq    %r10, %r11              # row_ptr += n*8
    addq    $8, %r12                # x1_ptr += 8
    incq    %rax
    cmpq    %rbx, %rax
    jl      outer_x1

    # ==========================================================
    # Part 2: x2 += A^T * y_2   (column-wise, implemented as row-wise update)
    # ==========================================================
    movq    %r9, %r11           # row_ptr_j = A
    xorq    %rax, %rax          # j = 0

outer_x2:
    vmovsd  (%r15,%rax,8), %xmm0      # load y_2[j]
    vbroadcastsd %xmm0, %ymm0         # broadcast to all 4 lanes of ymm0

    xorq    %rcx, %rcx                # i_offset = 0
    cmpq    %r8, %rcx
    jge     x2_scalar_start

x2_vec_loop:
    vmovupd (%r11,%rcx), %ymm1        # load A[j][i:i+4]
    vmovupd (%r13,%rcx), %ymm2        # load x2[i:i+4]
    vmulpd  %ymm1, %ymm0, %ymm1       # ymm1 = A * y_2[j]
    vaddpd  %ymm1, %ymm2, %ymm2       # x2 += ymm1
    vmovupd %ymm2, (%r13,%rcx)        # store back
    addq    $32, %rcx
    cmpq    %r8, %rcx
    jl      x2_vec_loop

x2_scalar_start:
    movq    %rcx, %rdx
    shrq    $3, %rdx                  # i = i_offset / 8
    cmpq    %rbx, %rdx
    jge     x2_next_row

x2_scalar_loop:
    vmovsd  (%r11,%rdx,8), %xmm1      # load A[j][i]
    vmovsd  (%r13,%rdx,8), %xmm2      # load x2[i]
    vmulsd  %xmm1, %xmm0, %xmm1       # xmm1 = A * y_2[j]  (xmm0 holds y_2[j] in low 64 bits)
    vaddsd  %xmm1, %xmm2, %xmm2       # x2[i] += product
    vmovsd  %xmm2, (%r13,%rdx,8)      # store back
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      x2_scalar_loop

x2_next_row:
    addq    %r10, %r11              # row_ptr_j += n*8
    incq    %rax
    cmpq    %rbx, %rax
    jl      outer_x2

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
