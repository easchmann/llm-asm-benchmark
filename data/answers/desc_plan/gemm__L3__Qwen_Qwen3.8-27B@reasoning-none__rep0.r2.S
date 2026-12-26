    .section .text
    .globl gemm
    .type gemm, @function
    .align 16

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into convenient registers
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %rcx = alpha (pointer), %r8 = beta (pointer), %r9 = C
    # A and B are on stack
    movq    48(%rsp), %r12      # r12 = A pointer
    movq    56(%rsp), %r13      # r13 = B pointer
    movq    %rdi, %r15          # r15 = ni
    movq    %rdx, %rbx          # rbx = nk
    movq    %r9,  %r14          # r14 = C pointer
    # %rsi = nj

    # Precompute B row stride in bytes (nj * 8)
    movq    %rsi, %rax
    imulq   $8, %rax
    movq    %rax, %r11          # r11 = nj * 8

    # Load alpha and beta into YMM registers
    movsd   0(%rcx), %xmm0      # alpha
    movsd   0(%r8),  %xmm1      # beta
    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta (broadcast)
    vzeroupper

    # i = 0
    xorl    %r10d, %r10d        # r10 = i

loop_i:
    cmpq    %r15, %r10
    jge     end_i

    # Compute row pointers for this i
    # A_row_ptr = A + i * nk * 8
    movq    %r10, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r9           # r9 = A_row_ptr

    # C_row_ptr = C + i * (nj * 8)
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    movq    %rax, %r8           # r8 = C_row_ptr

    # j_vec = 0
    xorl    %rdi, %rdi          # rdi = j_vec

vec_j_loop:
    # Check if we can process 4 more columns
    leaq    4(%rdi), %rax
    cmpq    %rsi, %rax
    jg      end_vec_j

    # Set up pointers for vectorized k-loop
    movq    %r9, %rcx           # rcx = A_ptr
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r13, %rax          # rax = B_ptr (start of this column block)
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r8, %rdx           # rdx = C_ptr (for this column block)

    # k = 0
    xorl    %ebp, %ebp          # ebp = k

    # Initialize accumulator
    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = 0 (accumulator)

    # k-loop for vectorized columns
    testq   %rbx, %rbx
    je      end_k_vec

k_loop_vec:
    vmovsd  (%rcx), %xmm1       # load A[i][k]
    vbroadcastsd %xmm1, %ymm1   # broadcast to ymm1
    vmovupd (%rax), %ymm4       # load 4 B values: B[k][j..j+3]
    vmulpd  %ymm1, %ymm4, %ymm4 # ymm4 = A * B
    vaddpd  %ymm0, %ymm4, %ymm0 # ymm0 += ymm4

    addq    $8, %rcx            # A_ptr += 8
    addq    %r11, %rax          # B_ptr += nj * 8
    incq    %rbp                # k++
    cmpq    %rbx, %rbp
    jl      k_loop_vec

end_k_vec:
    # Update C: C = beta * C + alpha * acc
    vmovupd (%rdx), %ymm1       # load old C values
    vmulpd  %ymm3, %ymm1, %ymm1 # ymm1 = beta * C
    vmulpd  %ymm2, %ymm0, %ymm0 # ymm0 = alpha * acc
    vaddpd  %ymm1, %ymm0, %ymm0 # ymm0 = beta*C + alpha*acc
    vmovupd %ymm0, (%rdx)       # store updated C
    vzeroupper

    # Next vector block
    addq    $4, %rdi
    jmp     vec_j_loop

end_vec_j:
    # Scalar remainder: process remaining columns one by one
    cmpq    %rdi, %rsi
    jge     end_i_increment

scalar_j_loop:
    cmpq    %rdi, %rsi
    jge     end_i_increment

    # Set up pointers for scalar k-loop
    movq    %r9, %rcx           # rcx = A_ptr
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r13, %rax          # rax = B_ptr
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r8, %rdx           # rdx = C_ptr

    # k = 0
    xorl    %ebp, %ebp          # ebp = k

    # Initialize scalar accumulator
    vpxor   %xmm0, %xmm0, %xmm0  # xmm0 = 0

    # k-loop for scalar column
    testq   %rbx, %rbx
    je      end_k_scalar

k_loop_scalar:
    vmovsd  (%rcx), %xmm1       # A[i][k]
    vmovsd  (%rax), %xmm2       # B[k][j]
    vmulpd  %xmm1, %xmm2, %xmm2 # xmm2 = A * B
    vaddpd  %xmm0, %xmm2, %xmm0 # xmm0 += xmm2

    addq    $8, %rcx            # A_ptr += 8
    addq    %r11, %rax          # B_ptr += nj * 8
    incq    %rbp                # k++
    cmpq    %rbx, %rbp
    jl      k_loop_scalar

end_k_scalar:
    # Update C: C = beta * C + alpha * acc
    vmovsd  (%rdx), %xmm1       # load old C
    vmulpd  %xmm3, %xmm1, %xmm1 # xmm1 = beta * C
    vmulpd  %xmm2, %xmm0, %xmm0 # xmm0 = alpha * acc
    vaddpd  %xmm1, %xmm0, %xmm0 # xmm0 = beta*C + alpha*acc
    vmovsd  %xmm0, (%rdx)       # store updated C
    vzeroupper

    # Next scalar column
    addq    $1, %rdi
    jmp     scalar_j_loop

end_i_increment:
    incq    %r10
    jmp     loop_i

end_i:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
