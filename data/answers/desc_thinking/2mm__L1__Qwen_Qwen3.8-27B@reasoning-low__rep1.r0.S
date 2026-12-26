.text
.globl mm2
.type mm2, @function
.size mm2, .-mm2

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %r11
    pushq %r10
    pushq %rbx
    subq $32, %rsp

    # Save floating-point arguments
    movsd %xmm0, -64(%rbp)   # alpha
    movsd %xmm1, -72(%rbp)   # beta

    # Save pointer/size arguments into registers
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8,  %r15          # tmp
    movq %r9,  %r11          # A
    movq 8(%rbp),  %r10      # B
    movq 16(%rbp), %r9       # C
    movq 24(%rbp), %r8       # D

    # Precompute byte-strides
    leaq (,%r12,8), %rax
    movq %rax, -80(%rbp)     # nj * 8
    leaq (,%r14,8), %rax
    movq %rax, -88(%rbp)     # nl * 8

    # ================================================================
    # Phase 1: tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ================================================================
    xorl %eax, %eax            # i = 0
.Lp1_i:
    # rsi = pointer to A[i][0]  = A + i*nk*8
    movq %rax, %rcx
    imulq %r13, %rcx           # rcx = i * nk
    leaq (%r11,%rcx,8), %rsi  # rsi = &A[i][0]

    xorl %edx, %edx            # j = 0
.Lp1_j:
    # rdi = pointer to B[0][j] = B + j*8
    leaq (%r10,%rdx,8), %rdi

    # Inner dot-product loop over k
    movq %r13, %rcx            # k count = nk
    xorps %xmm0, %xmm0         # sum = 0.0

.Lp1_k:
    movsd (%rsi), %xmm1        # A[i][k]
    movsd (%rdi), %xmm2        # B[k][j]
    mulsd %xmm2, %xmm1         # A[i][k] * B[k][j]
    addsd %xmm1, %xmm0         # sum += product
    addq $8, %rsi              # advance A pointer
    addq -80(%rbp), %rdi       # advance B pointer by nj*8
    decq %rcx
    jnz .Lp1_k

    # tmp[i][j] = alpha * sum
    movsd -64(%rbp), %xmm1    # alpha
    mulsd %xmm1, %xmm0         # alpha * sum

    # store to tmp + (i*nj + j)*8
    movq %rax, %rcx
    imulq %r12, %rcx           # rcx = i * nj
    addq %rdx, %rcx            # rcx = i * nj + j
    movsd %xmm0, (%r15,%rcx,8)

    incq %rdx
    cmpq %r12, %rdx
    jl .Lp1_j

    incq %rax
    cmpq %rbx, %rax
    jl .Lp1_i

    # ================================================================
    # Phase 2: D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]
    # ================================================================
    xorl %eax, %eax            # i = 0
.Lp2_i:
    # rsi = pointer to tmp[i][0] = tmp + i*nj*8
    movq %rax, %rcx
    imulq %r12, %rcx           # rcx = i * nj
    leaq (%r15,%rcx,8), %rsi  # rsi = &tmp[i][0]

    xorl %edx, %edx            # j = 0
.Lp2_j:
    # rdi = pointer to C[0][j] = C + j*8
    leaq (%r9,%rdx,8), %rdi

    # Inner dot-product loop over k (k ranges 0..nj-1)
    movq %r12, %rcx            # k count = nj
    xorps %xmm0, %xmm0         # sum = 0.0

.Lp2_k:
    movsd (%rsi), %xmm1        # tmp[i][k]
    movsd (%rdi), %xmm2        # C[k][j]
    mulsd %xmm2, %xmm1         # tmp[i][k] * C[k][j]
    addsd %xmm1, %xmm0         # sum += product
    addq $8, %rsi              # advance tmp pointer
    addq -88(%rbp), %rdi       # advance C pointer by nl*8
    decq %rcx
    jnz .Lp2_k

    # D[i][j] = beta * D[i][j] + sum
    # address = D + (i*nl + j)*8
    movq %rax, %rcx
    imulq %r14, %rcx           # rcx = i * nl
    addq %rdx, %rcx            # rcx = i * nl + j
    leaq (%r8,%rcx,8), %rcx   # rcx = &D[i][j]

    movsd -72(%rbp), %xmm1    # beta
    movsd (%rcx), %xmm2        # D[i][j]
    mulsd %xmm1, %xmm2         # beta * D[i][j]
    addsd %xmm0, %xmm2         # + sum
    movsd %xmm2, (%rcx)        # D[i][j] = result

    incq %rdx
    cmpq %r14, %rdx
    jl .Lp2_j

    incq %rax
    cmpq %rbx, %rax
    jl .Lp2_i

    # ================================================================
    # Epilogue
    # ================================================================
    addq $32, %rsp
    popq %rbx
    popq %r10
    popq %r11
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
