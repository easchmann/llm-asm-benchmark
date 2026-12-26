.section .text
.globl trmm
.type trmm, @function

trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # %rbx = m
    # %rbp = n
    # %r12 = stride_A = m*8
    # %r13 = stride_B = n*8
    # %r14 = A (base address)
    # %r15 = B (base address)
    # %rdi = i (outer loop counter)
    # %r9  = n_vec (largest multiple of 4 <= n)
    # %r10 = ptr_A_start (address of A[i+1][i])
    # %r11 = B_i (address of B[i][0])
    # %r8  = current_ptr_A (inside k-loop)
    # %rsi = current_ptr_B (inside k-loop)
    # %rcx = k loop counter
    # %rdx = j_chunk / j (column index)
    # %xmm0/%ymm0 = alpha (broadcast)

    movq    %rdi, %rbx          # m
    movq    %rsi, %rbp          # n
    movq    %rcx, %r14          # A
    movq    %r8,  %r15          # B

    # Compute strides
    leaq    (%rbx,%rbx,4), %r12 # m*8? Wait: m*8 = m*8. Better: leaq (%rbx, %rbx, 2) -> m*3? No.
    # stride_A = m * 8
    leaq    (%rbx,%rbx,2), %r12 # m*3? Actually m*8 = m*8. Use shift: salq $3, %rbx? But we need rbx for m.
    # Let's do: movq %rbx, %r12; salq $3, %r12
    movq    %rbx, %r12
    salq    $3, %r12            # stride_A = m * 8
    movq    %rbp, %r13
    salq    $3, %r13            # stride_B = n * 8

    # Broadcast alpha to ymm0 (xmm0 holds alpha)
    vbroadcastsd %xmm0, %ymm0

    # Outer loop over i = 0 .. m-1
    xorq    %rdi, %rdi          # i = 0
    jmp     .L_outer_cond

.L_outer_loop:
    # Compute ptr_A_start = address of A[i+1][i]
    # base_A_i = A + i*8
    leaq    (%r14,%rdi,8), %r10     # %r10 = base_A_i
    movq    %rdi, %rax
    incq    %rax                    # i+1
    imulq   %r12, %rax              # (i+1)*stride_A
    addq    %rax, %r10              # %r10 = ptr_A_start (preserved for all j_chunk)

    # Compute B_i = B + i*stride_B
    movq    %rdi, %rax
    imulq   %r13, %rax              # i*stride_B
    leaq    (%r15,%rax), %r11       # %r11 = B_i (preserved for all j_chunk)

    # n_vec = n & ~3
    movq    %rbp, %r9
    andq    $-4, %r9                # %r9 = n_vec

    # Vector loop over j_chunk = 0, 4, 8, ..., n_vec-4
    xorq    %rdx, %rdx              # j_chunk = 0
    cmpq    %r9, %rdx
    jge     .L_vec_done

.L_vec_loop:
    # Load B[i][j_chunk] (4 doubles)
    vmovupd (%r11,%rdx,8), %ymm1

    # Initialize k-loop: k from i+1 to m-1
    movq    %rbx, %rcx
    subq    %rdi, %rcx
    decq    %rcx                    # rcx = m - i - 1
    jle     .L_k_done_vec

    movq    %r10, %r8               # current_ptr_A = ptr_A_start
    leaq    (%r11,%r13), %rsi       # current_ptr_B = B_i + stride_B (start of row i+1)

.L_k_loop_vec:
    # Load A[k][i] and broadcast
    vmovsd  (%r8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][j_chunk] (4 doubles)
    vmovupd (%rsi,%rdx,8), %ymm3

    # ymm1 += ymm2 * ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1

    # Advance pointers
    addq    %r12, %r8               # next row in A
    addq    %r13, %rsi              # next row in B
    decq    %rcx
    jg      .L_k_loop_vec

.L_k_done_vec:
    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store result to B[i][j_chunk]
    vmovupd %ymm1, (%r11,%rdx,8)

    # Next vector chunk
    addq    $4, %rdx
    cmpq    %r9, %rdx
    jl      .L_vec_loop

.L_vec_done:
    # Scalar remainder loop for j = n_vec .. n-1
    movq    %r9, %rdx               # j = n_vec
    cmpq    %rbp, %rdx
    jge     .L_scalar_done

.L_scalar_loop:
    # Load B[i][j]
    vmovsd  (%r11,%rdx,8), %xmm1

    # Initialize k-loop
    movq    %rbx, %rcx
    subq    %rdi, %rcx
    decq    %rcx
    jle     .L_k_done_scalar

    movq    %r10, %r8               # current_ptr_A = ptr_A_start
    leaq    (%r11,%r13), %rsi       # current_ptr_B = B_i + stride_B

.L_k_loop_scalar:
    vmovsd  (%r8), %xmm2            # A[k][i]
    vmovsd  (%rsi,%rdx,8), %xmm3    # B[k][j]
    vfmadd231sd %xmm2, %xmm3, %xmm1 # xmm1 += xmm2 * xmm3

    addq    %r12, %r8
    addq    %r13, %rsi
    decq    %rcx
    jg      .L_k_loop_scalar

.L_k_done_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1     # multiply by alpha
    vmovsd  %xmm1, (%r11,%rdx,8)    # store B[i][j]

    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .L_scalar_loop

.L_scalar_done:
    # Next i
    incq    %rdi

.L_outer_cond:
    cmpq    %rbx, %rdi
    jl      .L_outer_loop

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
