.section .text
.align 16
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers (System V AMD64 ABI):
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    movq    %rdi, %rbx            # rbx = n (loop count outer)
    movq    %rsi, %r12            # r12 = A base
    movq    %rdx, %r13            # r13 = B base
    movq    %rcx, %r14            # r14 = tmp base
    movq    %r8,  %r15            # r15 = x base
    # r9 = y base (keep in r9)

    movapd  %xmm0, %xmm2          # xmm2 = alpha (save)
    movapd  %xmm1, %xmm3          # xmm3 = beta  (save)

    # Precompute row stride in bytes: n * 8
    leaq    (,%rbx,8), %r10       # r10 = n * 8

    # Outer loop index i in %rax (starts at 0)
    xorq    %rax, %rax

    # Pointers to current row of A and B
    movq    %r12, %rsi            # rsi = A_row_ptr = A + i * n * 8
    movq    %r13, %rdi            # rdi = B_row_ptr = B + i * n * 8

.outer_loop:
    # Vector accumulators for tmp[i] and y[i]
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = tmp_acc (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = y_acc   (4 doubles)

    # Inner loop index j in %rcx (starts at 0)
    xorq    %rcx, %rcx

    # Vector loop limit: largest multiple of 4 <= n
    movq    %rbx, %rdx
    andq    $-4, %rdx             # rdx = n_vec4

.vec_loop:
    cmpq    %rdx, %rcx
    jge     .vec_loop_end

    # Load 4 doubles from A[row], B[row], x
    vmovupd (%rsi,%rcx,8), %ymm4          # A[i*n + j .. j+3]
    vmovupd (%rdi,%rcx,8), %ymm5          # B[i*n + j .. j+3]
    vmovupd (%r15,%rcx,8), %ymm6          # x[j .. j+3]

    # Multiply and accumulate
    vmulpd  %ymm6, %ymm4, %ymm4           # ymm4 = A * x
    vmulpd  %ymm6, %ymm5, %ymm5           # ymm5 = B * x
    vaddpd  %ymm4, %ymm0, %ymm0           # tmp_acc += A*x
    vaddpd  %ymm5, %ymm1, %ymm1           # y_acc   += B*x

    addq    $4, %rcx
    jmp     .vec_loop

.vec_loop_end:
    # Horizontal sum of ymm0 (tmp_acc) -> xmm0
    vextractf128 $1, %ymm0, %xmm4         # high 128 bits
    vaddpd       %xmm4, %xmm0, %xmm0      # add low + high
    vhaddpd      %xmm0, %xmm0, %xmm0      # horizontal add -> xmm0[0] = sum

    # Horizontal sum of ymm1 (y_acc) -> xmm1
    vextractf128 $1, %ymm1, %xmm4
    vaddpd       %xmm4, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1      # xmm1[0] = sum

    # Scalar remainder loop (j from n_vec4 to n-1)
    cmpq    %rbx, %rcx
    jge     .rem_loop_end

.rem_loop:
    vmovsd  (%rsi,%rcx,8), %xmm4          # A[i*n + j]
    vmovsd  (%rdi,%rcx,8), %xmm5          # B[i*n + j]
    vmovsd  (%r15,%rcx,8), %xmm6          # x[j]

    vmulsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm0, %xmm0           # tmp_i += A*x
    vaddsd  %xmm5, %xmm1, %xmm1           # y_i   += B*x

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .rem_loop

.rem_loop_end:
    # Store tmp[i] = tmp_i
    vmovsd  %xmm0, (%r14,%rax,8)

    # y_i = alpha * tmp_i + beta * y_i
    vmulsd  %xmm2, %xmm0, %xmm0           # xmm0 = alpha * tmp_i
    vmulsd  %xmm3, %xmm1, %xmm1           # xmm1 = beta * y_i
    vaddsd  %xmm1, %xmm0, %xmm0           # xmm0 = y_i

    # Store y[i]
    vmovsd  %xmm0, (%r9,%rax,8)

    # Advance to next row: row_ptr += n*8
    addq    %r10, %rsi
    addq    %r10, %rdi

    incq    %rax
    cmpq    %rbx, %rax
    jne     .outer_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
