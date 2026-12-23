# gemm.S - complete correct implementation
    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # C
    movq    %r8, %rbx           # A
    movq    %r9, %rbp           # B

    vmovapd %xmm0, %xmm6        # alpha
    vmovapd %xmm1, %xmm7        # beta

    # Loop over i - use r8 as loop counter (scratch register)
    xorq    %r8, %r8            # i = 0
.Li_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    # Loop over j - use r9 as loop counter (scratch register)
    xorq    %r9, %r9            # j = 0
.Lj_loop:
    cmpq    %r13, %r9
    jge     .Lnext_i

    # Compute C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
    
    # Load C[i][j] and scale by beta
    # Address = C + (i*nj + j)*8
    movq    %r8, %r10           # i
    imulq   %r13, %r10          # i*nj
    addq    %r9, %r10           # i*nj + j
    vmovsd  (%r15,%r10,8), %xmm2 # C[i][j]
    vmulsd  %xmm7, %xmm2, %xmm2 # beta*C[i][j]

    # Sum over k - use r11 as k counter (scratch register)
    xorq    %r11, %r11          # k = 0
    vxorpd  %xmm3, %xmm3, %xmm3 # sum = 0.0
.Lk_loop:
    cmpq    %r14, %r11
    jge     .Lend_k

    # A[i][k] address = A + (i*nk + k)*8
    movq    %r8, %r10           # i
    imulq   %r14, %r10          # i*nk
    addq    %r11, %r10          # i*nk + k
    vmovsd  (%rbx,%r10,8), %xmm4 # A[i][k]

    # B[k][j] address = B + (k*nj + j)*8
    movq    %r11, %r10          # k
    imulq   %r13, %r10          # k*nj
    addq    %r9, %r10           # k*nj + j
    vmovsd  (%rbp,%r10,8), %xmm5 # B[k][j]

    vfmadd231sd %xmm4, %xmm5, %xmm3  # sum += A[i][k]*B[k][j]

    incq    %r11
    jmp     .Lk_loop

.Lend_k:
    # sum = alpha * sum + beta*C[i][j]
    vfmadd231sd %xmm6, %xmm3, %xmm2  # xmm2 = alpha*sum + xmm2
    # Store back to C[i][j]
    movq    %r8, %r10           # i
    imulq   %r13, %r10          # i*nj
    addq    %r9, %r10           # i*nj + j
    vmovsd  %xmm2, (%r15,%r10,8)  # C[i][j] = result

    incq    %r9
    jmp     .Lj_loop

.Lnext_i:
    incq    %r8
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
