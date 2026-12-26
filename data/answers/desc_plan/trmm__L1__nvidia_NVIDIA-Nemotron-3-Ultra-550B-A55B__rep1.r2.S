.section .text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers (System V AMD64):
    #   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Broadcast alpha to all lanes of ymm0 (for vector) and keep in xmm0 (for scalar)
    vbroadcastsd %xmm0, %ymm0

    # Precompute row strides in bytes
    leaq    (,%r12,8), %r8      # r8 = A_row_stride = m * 8
    leaq    (,%r13,8), %r9      # r9 = B_row_stride = n * 8

    xorq    %rbx, %rbx          # rbx = i = 0

.Louter_loop:
    cmpq    %rbx, %r12
    jge     .Louter_done        # if i >= m, exit

    # ---- Compute base pointers for this i ---------------------------------
    # A_start = A + i*8 + (i+1)*A_row_stride  (address of A[i+1][i])
    leaq    (%r14,%rbx,8), %rsi         # rsi = A + i*8
    movq    %rbx, %rax
    imulq   %r8, %rax                   # rax = i * A_row_stride
    addq    %r8, %rax                   # rax = (i+1) * A_row_stride
    addq    %rax, %rsi                  # rsi = A_start

    # B_row_start = B + (i+1)*B_row_stride  (address of B[i+1][0])
    movq    %rbx, %rax
    imulq   %r9, %rax
    addq    %r9, %rax
    addq    %r15, %rax
    movq    %rax, %rdi                  # rdi = B_row_start

    # B_i_base = B + i*B_row_stride  (address of B[i][0])
    movq    %rbx, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    movq    %rax, %r10                  # r10 = B_i_base

    xorq    %rdx, %rdx                  # rdx = j0 = 0

.Lmiddle_loop:
    # Process columns in chunks of 4 (AVX2)
    movq    %r13, %rax
    andq    $-4, %rax                   # rax = n & ~3  (largest multiple of 4 <= n)
    cmpq    %rax, %rdx
    jae     .Lscalar_loop               # if j0 >= n_rounded_down, handle remainder

    # ---- Vectorized chunk of 4 columns ------------------------------------
    movq    %rsi, %r11                  # r11 = A_ptr = A_start
    leaq    (%rdi,%rdx,8), %rax         # rax = B_ptr = B_row_start + j0*8
    vxorpd  %ymm4, %ymm4, %ymm4         # ymm4 = accumulator = 0

    # Inner loop count: k from i+1 to m-1  ->  count = m - i - 1
    movq    %r12, %rcx
    subq    %rbx, %rcx
    subq    $1, %rcx
    jle     .Linner_done_vector         # skip if count <= 0

.Linner_loop_vector:
    vbroadcastsd (%r11), %ymm1          # ymm1 = broadcast(A[k][i])
    vmovupd      (%rax), %ymm2          # ymm2 = B[k][j0:j0+4]
    vmulpd       %ymm1, %ymm2, %ymm2    # ymm2 *= ymm1
    vaddpd       %ymm2, %ymm4, %ymm4    # accumulator += ymm2
    addq         %r8, %r11              # A_ptr += A_row_stride
    addq         %r9, %rax              # B_ptr += B_row_stride
    decq         %rcx
    jne          .Linner_loop_vector

.Linner_done_vector:
    vmovupd (%r10,%rdx,8), %ymm3        # ymm3 = B[i][j0:j0+4]
    vaddpd  %ymm3, %ymm4, %ymm4         # accumulator += B[i][j]
    vmulpd  %ymm0, %ymm4, %ymm4         # accumulator *= alpha
    vmovupd %ymm4, (%r10,%rdx,8)        # store result

    addq    $4, %rdx                    # j0 += 4
    jmp     .Lmiddle_loop

.Lscalar_loop:
    # ---- Scalar remainder loop (1–3 columns) -------------------------------
    cmpq    %rdx, %r13
    jge     .Louter_next                # if j0 >= n, done with columns

.Lscalar_loop_body:
    movq    %rsi, %r11                  # r11 = A_ptr = A_start
    leaq    (%rdi,%rdx,8), %rax         # rax = B_ptr = B_row_start + j*8
    vxorpd  %xmm4, %xmm4, %xmm4         # xmm4 = accumulator = 0

    movq    %r12, %rcx
    subq    %rbx, %rcx
    subq    $1, %rcx
    jle     .Lscalar_inner_done

.Lscalar_inner_loop:
    vmovsd (%r11), %xmm1                # xmm1 = A[k][i]
    vmovsd (%rax), %xmm2                # xmm2 = B[k][j]
    vmulsd %xmm1, %xmm2, %xmm2          # xmm2 *= xmm1
    vaddsd %xmm2, %xmm4, %xmm4          # accumulator += xmm2
    addq   %r8, %r11                    # A_ptr += A_row_stride
    addq   %r9, %rax                    # B_ptr += B_row_stride
    decq   %rcx
    jne    .Lscalar_inner_loop

.Lscalar_inner_done:
    vmovsd (%r10,%rdx,8), %xmm3         # xmm3 = B[i][j]
    vaddsd %xmm3, %xmm4, %xmm4          # accumulator += B[i][j]
    vmulsd %xmm0, %xmm4, %xmm4          # accumulator *= alpha
    vmovsd %xmm4, (%r10,%rdx,8)         # store result

    incq   %rdx
    cmpq   %rdx, %r13
    jl     .Lscalar_loop_body

.Louter_next:
    incq    %rbx                        # i++
    jmp     .Louter_loop

.Louter_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
