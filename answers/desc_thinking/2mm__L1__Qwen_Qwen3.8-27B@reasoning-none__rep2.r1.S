    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Arguments (System V x86-64):
    #   %rdi = ni
    #   %rsi = nj
    #   %rdx = nk
    #   %rcx = nl
    #   %r8  = alpha (double in lower 64 bits)
    #   %r9  = beta  (double in lower 64 bits)
    #   stack: tmp, A, B, C, D (in that order, 16-byte aligned)

    # Save registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Allocate space for alpha and beta
    subq $32, %rsp

    # Save alpha and beta
    movq %r8, -8(%rsp)
    movq %r9, -16(%rsp)

    # Load pointer arguments from stack
    movq 8(%rbp), %rbx      # tmp
    movq 16(%rbp), %r10     # A
    movq 24(%rbp), %r11     # B
    movq 32(%rbp), %r8      # C
    movq 40(%rbp), %r9      # D

    # Save dimensions
    movq %rdi, %r12         # ni
    movq %rsi, %r13         # nj
    movq %rdx, %r14         # nk
    movq %rcx, %r15         # nl

    # -----------------------------------------------------------
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # -----------------------------------------------------------

    xorl %edi, %edi         # i = 0

.phase1_i:
    cmpq %r12, %rdi
    jae .phase1_done

    # Pointers to A[i] and tmp[i]
    movq %rdi, %rax
    imulq %r14, %rax           # rax = i * nk
    leaq (%r10,%rax,8), %rax   # rax = &A[i][0]

    movq %rdi, %rcx
    imulq %r13, %rcx           # rcx = i * nj
    leaq (%rbx,%rcx,8), %rcx  # rcx = &tmp[i][0]

    xorl %esi, %esi            # j = 0

.phase1_j:
    cmpq %r13, %rsi
    jae .phase1_next_i

    # Compute dot product of A[i,*] and B[*,j]
    xorpd %xmm0, %xmm0        # accumulator = 0
    xorl %edx, %edx           # k = 0

.phase1_k:
    cmpq %r14, %rdx
    jae .phase1_k_done

    # Load A[i*nk + k]: rax + k*8
    movsd (%rax,%rdx,8), %xmm1

    # Load B[k*nj + j]
    movq %rdx, %rax            # rax = k
    imulq %r13, %rax           # rax = k * nj
    leaq (%rax,%rsi), %rax     # rax = k*nj + j
    leaq (%r11,%rax,8), %rax   # rax = &B[k*nj+j]
    movsd (%rax), %xmm2        # xmm2 = B[k][j]

    mulsd %xmm1, %xmm2         # xmm2 = A[i][k] * B[k][j]
    addsd %xmm2, %xmm0         # accumulate

    incq %rdx
    jmp .phase1_k

.phase1_k_done:
    # Multiply by alpha
    movsd -8(%rsp), %xmm1      # xmm1 = alpha
    mulsd %xmm1, %xmm0         # xmm0 = alpha * sum

    # Store to tmp[i*nj + j]
    movsd %xmm0, (%rcx,%rsi,8)

    incq %rsi
    jmp .phase1_j

.phase1_next_i:
    incq %rdi
    jmp .phase1_i

.phase1_done:
    # -----------------------------------------------------------
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # -----------------------------------------------------------

    xorl %edi, %edi            # i = 0

.phase2_i:
    cmpq %r12, %rdi
    jae .phase2_done

    # Pointers to tmp[i] and D[i]
    movq %rdi, %rax
    imulq %r13, %rax           # rax = i * nj
    leaq (%rbx,%rax,8), %rax   # rax = &tmp[i][0]

    movq %rdi, %rcx
    imulq %r15, %rcx           # rcx = i * nl
    leaq (%r9,%rcx,8), %rcx    # rcx = &D[i][0]

    xorl %esi, %esi            # j = 0

.phase2_j:
    cmpq %r15, %rsi
    jae .phase2_next_i

    # Compute dot product of tmp[i,*] and C[*,j]
    xorpd %xmm0, %xmm0        # accumulator = 0
    xorl %edx, %edx           # k = 0

.phase2_k:
    cmpq %r13, %rdx
    jae .phase2_k_done

    # Load tmp[i*nj + k]: rax + k*8
    movsd (%rax,%rdx,8), %xmm1

    # Load C[k*nl + j]
    movq %rdx, %rax            # rax = k
    imulq %r15, %rax           # rax = k * nl
    leaq (%rax,%rsi), %rax     # rax = k*nl + j
    leaq (%r8,%rax,8), %rax    # rax = &C[k*nl+j]
    movsd (%rax), %xmm2        # xmm2 = C[k][j]

    mulsd %xmm1, %xmm2         # xmm2 = tmp[i][k] * C[k][j]
    addsd %xmm2, %xmm0         # accumulate

    incq %rdx
    jmp .phase2_k

.phase2_k_done:
    # D[i][j] = beta * D[i][j] + sum
    movsd (%rcx,%rsi,8), %xmm1  # xmm1 = D[i][j]

    movsd -16(%rsp), %xmm2      # xmm2 = beta
    mulsd %xmm2, %xmm1           # xmm1 = beta * D[i][j]
    addsd %xmm0, %xmm1           # xmm1 = beta*D[i][j] + sum

    movsd %xmm1, (%rcx,%rsi,8)  # store back

    incq %rsi
    jmp .phase2_j

.phase2_next_i:
    incq %rdi
    jmp .phase2_i

.phase2_done:
    # Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
