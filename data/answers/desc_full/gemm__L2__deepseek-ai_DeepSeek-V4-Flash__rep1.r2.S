.file "gemm.s"
.text
.globl gemm
.type gemm, @function

# SYSTEM V AMD64 CALLING CONVENTION:
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # stack alignment

    # Broadcast scalars to all 4 lanes (use SSE only)
    movapd  %xmm0, %xmm8
    shufpd  $0, %xmm8, %xmm8        # {alpha, alpha}
    movapd  %xmm8, %xmm9
    unpcklpd %xmm8, %xmm9           # {alpha, alpha, alpha, alpha}
    movapd  %xmm1, %xmm10
    shufpd  $0, %xmm10, %xmm10      # {beta, beta}
    movapd  %xmm10, %xmm11
    unpcklpd %xmm10, %xmm11         # {beta, beta, beta, beta}

    # Preserve sizes
    movq    %rdi, %r10              # r10 = ni
    movq    %rsi, %r11              # r11 = nj
    movq    %rdx, %r12              # r12 = nk

    # Main loop over i (rows of C)
    xorq    %r13, %r13              # i = 0
.Li_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    # Compute A_row_ptr = A + i*nk
    imulq   %r12, %r13, %rax        # rax = i*nk
    leaq    (%r8,%rax,8), %r14      # r14 = &A[i][0]

    # Compute C_row_ptr = C + i*nj
    imulq   %r11, %r13, %rax        # rax = i*nj
    leaq    (%rcx,%rax,8), %r15     # r15 = &C[i][0]

    # Loop over j in steps of 4 (vectorized)
    xorq    %rbx, %rbx              # j = 0
.Lj_loop:
    cmpq    %r11, %rbx
    jge     .Lnext_i

    # Check if we have at least 4 columns left
    movq    %r11, %rax
    subq    %rbx, %rax              # rax = nj - j
    cmpq    $4, %rax
    jl      .Lscalar_tail

    # Initialize accumulator for 4 C elements: beta * C[i][j..j+3]
    movupd  (%r15,%rbx,8), %xmm4    # xmm4 = C[i][j..j+1]
    mulpd   %xmm11, %xmm4           # xmm4 = beta * C[i][j..j+1]
    movupd  16(%r15,%rbx,8), %xmm5  # xmm5 = C[i][j+2..j+3]
    mulpd   %xmm11, %xmm5           # xmm5 = beta * C[i][j+2..j+3]

    # Dot product loop: sum_k A[i][k] * B[k][j..j+3]
    xorq    %rax, %rax              # k = 0
    xorpd   %xmm6, %xmm6            # ymm6 = 0 (accumulator for first 2)
    xorpd   %xmm7, %xmm7            # ymm7 = 0 (accumulator for last 2)

.Lk_loop_vec:
    cmpq    %r12, %rax
    jge     .Lk_done_vec

    # Load A[i][k] (scalar)
    movsd   (%r14,%rax,8), %xmm12   # xmm12 = A[i][k]
    shufpd  $0, %xmm12, %xmm12      # {A[i][k], A[i][k]}

    # Load B[k][j..j+3]
    imulq   %r11, %rax, %rdx        # rdx = k*nj
    addq    %rbx, %rdx              # rdx = k*nj + j
    leaq    (%r9,%rdx,8), %rdi      # rdi = &B[k][j]
    movupd  (%rdi), %xmm13          # xmm13 = B[k][j..j+1]
    movupd  16(%rdi), %xmm14        # xmm14 = B[k][j+2..j+3]

    # Multiply and add
    mulpd   %xmm12, %xmm13          # tmp = {A,B} * {B0,B1}
    addpd   %xmm13, %xmm6           # acc0 += tmp
    mulpd   %xmm12, %xmm14          # tmp = {A,B} * {B2,B3}
    addpd   %xmm14, %xmm7           # acc1 += tmp

    incq    %rax
    jmp     .Lk_loop_vec

.Lk_done_vec:
    # Multiply dot product by alpha and add to beta*C
    mulpd   %xmm9, %xmm6            # xmm6 = alpha * sum0
    mulpd   %xmm9, %xmm7            # xmm7 = alpha * sum1
    addpd   %xmm6, %xmm4            # xmm4 = beta*C + alpha*sum0
    addpd   %xmm7, %xmm5            # xmm5 = beta*C + alpha*sum1
    movupd  %xmm4, (%r15,%rbx,8)    # store C[i][j..j+1]
    movupd  %xmm5, 16(%r15,%rbx,8)  # store C[i][j+2..j+3]

    addq    $4, %rbx                # j += 4
    jmp     .Lj_loop

.Lscalar_tail:
    # Handle remaining 1-3 columns scalar
    movq    %rbx, %rdx              # j = rbx
.Ls_tail_loop:
    cmpq    %r11, %rdx
    jge     .Lnext_i

    # Scalar computation: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
    # Load C[i][j]
    movsd   (%r15,%rdx,8), %xmm2    # xmm2 = C[i][j]
    mulsd   %xmm1, %xmm2            # xmm2 = beta * C[i][j]

    # Dot product scalar
    xorq    %rax, %rax              # k = 0
    xorpd   %xmm3, %xmm3            # sum = 0
.Lk_loop_scalar:
    cmpq    %r12, %rax
    jge     .Lk_done_scalar

    # A[i][k]
    movsd   (%r14,%rax,8), %xmm6    # xmm6 = A[i][k]

    # B[k][j] = B + (k*nj + j)
    imulq   %r11, %rax, %rcx        # rcx = k*nj
    addq    %rdx, %rcx              # rcx = k*nj + j
    movsd   (%r9,%rcx,8), %xmm7     # xmm7 = B[k][j]

    mulsd   %xmm6, %xmm7            # tmp = A * B
    addsd   %xmm7, %xmm3            # sum += tmp

    incq    %rax
    jmp     .Lk_loop_scalar

.Lk_done_scalar:
    mulsd   %xmm0, %xmm3            # alpha * sum
    addsd   %xmm3, %xmm2            # beta*C + alpha*sum
    movsd   %xmm2, (%r15,%rdx,8)    # store to C[i][j]

    incq    %rdx
    jmp     .Ls_tail_loop

.Lnext_i:
    incq    %r13
    jmp     .Li_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
