.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # r10 = n (from rdi)
    movq    %rdi, %r10

    # Broadcast alpha and beta to YMM registers (also keeps scalars in xmm2, xmm3)
    vbroadcastsd %xmm0, %ymm2          # alpha in ymm2, xmm2
    vbroadcastsd %xmm1, %ymm3          # beta in ymm3, xmm3

    # row_stride = n * 8 (bytes)
    movq    %r10, %rax
    shlq    $3, %rax
    movq    %rax, %r12                 # r12 = row_stride

    # Initialize row pointers
    movq    %rsi, %r13                 # r13 = A_row_start
    movq    %rdx, %r14                 # r14 = B_row_start

    # tmp_ptr in %rcx, y_ptr in %r9, x_base in %r8 (per calling convention)
    # i in %rdi
    xorq    %rdi, %rdi                 # i = 0

.outer_loop:
    cmpq    %r10, %rdi
    jge     .outer_done

    # Zero vector accumulators
    vxorpd  %ymm4, %ymm4, %ymm4        # vtmp = 0
    vxorpd  %ymm5, %ymm5, %ymm5        # vy = 0

    # Vectorized part: process 4 elements per iteration
    movq    %r10, %rax
    shrq    $2, %rax                   # rax = n / 4
    xorq    %r11, %r11                 # j = 0
    testq   %rax, %rax
    jz      .scalar_part

.vector_loop:
    vmovupd (%r13,%r11,8), %ymm6       # load 4 doubles from A[i*n + j]
    vmovupd (%r14,%r11,8), %ymm7       # load 4 doubles from B[i*n + j]
    vmovupd (%r8,%r11,8), %ymm8        # load 4 doubles from x[j]
    vmulpd  %ymm6, %ymm8, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm4        # vtmp += A * x
    vmulpd  %ymm7, %ymm8, %ymm9
    vaddpd  %ymm5, %ymm9, %ymm5        # vy += B * x
    addq    $4, %r11
    decq    %rax
    jnz     .vector_loop

.scalar_part:
    # Horizontal sum of vtmp (ymm4) -> xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm4, %xmm6, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

    # Horizontal sum of vy (ymm5) -> xmm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm5, %xmm6, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    # Remainder loop for (n % 4) elements
    cmpq    %r10, %r11
    jge     .remainder_done

.remainder_loop:
    vmovsd  (%r13,%r11,8), %xmm6       # A[i*n + j]
    vmovsd  (%r14,%r11,8), %xmm7       # B[i*n + j]
    vmovsd  (%r8,%r11,8), %xmm8        # x[j]
    vmulsd  %xmm6, %xmm8, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm4        # tmp_i += A * x
    vmulsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm5        # y_i += B * x
    incq    %r11
    cmpq    %r10, %r11
    jl      .remainder_loop

.remainder_done:
    # Store tmp[i] = tmp_i (sum of A*x)
    vmovsd  %xmm4, (%rcx)              # tmp[i] = tmp_i

    # Compute y[i] = alpha * tmp_i + beta * y_i
    vmulsd  %xmm4, %xmm2, %xmm4        # alpha * tmp_i
    vmulsd  %xmm5, %xmm3, %xmm5        # beta * y_i
    vaddsd  %xmm4, %xmm5, %xmm5        # y_i = alpha*tmp_i + beta*y_i
    vmovsd  %xmm5, (%r9)               # y[i] = y_i

    # Advance pointers for next row
    addq    $8, %rcx                   # tmp++
    addq    $8, %r9                    # y++
    addq    %r12, %r13                 # A_row_start += row_stride
    addq    %r12, %r14                 # B_row_start += row_stride

    incq    %rdi                       # i++
    jmp     .outer_loop

.outer_done:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size gesummv, .-gesummv
