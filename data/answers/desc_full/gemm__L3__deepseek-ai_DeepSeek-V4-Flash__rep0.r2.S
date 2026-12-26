    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V AMD64 calling convention:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save parameters
    mov    %rdi, %r10          # r10 = ni
    mov    %rsi, %r11          # r11 = nj
    mov    %rdx, %r12          # r12 = nk
    mov    %rcx, %r13          # r13 = C
    mov    %r8,  %r14          # r14 = A
    mov    %r9,  %r15          # r15 = B

    # Broadcast alpha and beta to xmm registers
    vshufpd $0, %xmm0, %xmm0, %xmm8   # xmm8 = alpha, alpha (broadcast)
    vshufpd $0, %xmm1, %xmm1, %xmm9   # xmm9 = beta, beta (broadcast)

    # Main loop: for i in 0..ni-1
    xor    %rbx, %rbx          # rbx = i = 0
i_loop:
    cmp    %r10, %rbx
    jge    done

    # For j in 0..nj-1
    xor    %rcx, %rcx          # rcx = j = 0
j_loop:
    cmp    %r11, %rcx
    jge    i_loop_next

    # Compute C[i][j] = beta*C[i][j] + alpha * sum_k(A[i][k]*B[k][j])
    
    # Load C[i][j]
    mov    %rbx, %rax          # rax = i
    imul   %r11, %rax          # rax = i * nj
    add    %rcx, %rax          # rax = i*nj + j
    lea    (%r13,%rax,8), %rdx # rdx = &C[i][j]
    vmovsd (%rdx), %xmm10      # xmm10 = C[i][j]
    
    # Compute beta * C[i][j]
    vmulsd %xmm9, %xmm10, %xmm10  # xmm10 = beta * C[i][j]

    # Accumulate sum_k(A[i][k]*B[k][j]) in xmm11
    vxorpd %xmm11, %xmm11, %xmm11  # xmm11 = 0

    # k = 0
    xor    %rax, %rax          # rax = k = 0
    
k_loop:
    cmp    %r12, %rax
    jge    k_done

    # Compute A[i][k]
    mov    %rbx, %rsi          # rsi = i
    imul   %r12, %rsi          # rsi = i * nk
    add    %rax, %rsi          # rsi = i*nk + k
    lea    (%r14,%rsi,8), %rsi # rsi = &A[i][k]
    vmovsd (%rsi), %xmm12      # xmm12 = A[i][k]

    # Compute B[k][j]
    mov    %rax, %rdi          # rdi = k
    imul   %r11, %rdi          # rdi = k * nj
    add    %rcx, %rdi          # rdi = k*nj + j
    lea    (%r15,%rdi,8), %rdi # rdi = &B[k][j]
    vmovsd (%rdi), %xmm13      # xmm13 = B[k][j]

    # Multiply and accumulate
    vmulsd %xmm13, %xmm12, %xmm14  # xmm14 = A[i][k] * B[k][j]
    vaddsd %xmm14, %xmm11, %xmm11  # xmm11 += A[i][k]*B[k][j]

    inc    %rax                # k++
    jmp    k_loop

k_done:
    # Now xmm11 = sum_k(A[i][k]*B[k][j])
    
    # Compute alpha * sum
    vmulsd %xmm8, %xmm11, %xmm11  # xmm11 = alpha * sum

    # Compute beta*C[i][j] + alpha*sum
    vaddsd %xmm11, %xmm10, %xmm10  # xmm10 = beta*C[i][j] + alpha*sum

    # Store result
    vmovsd %xmm10, (%rdx)

    inc    %rcx                # j++
    jmp    j_loop

i_loop_next:
    inc    %rbx                # i++
    jmp    i_loop

done:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size gemm, .-gemm
