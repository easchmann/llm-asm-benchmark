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
    pushq %rbx
    subq $48, %rsp

    # Save floating-point arguments
    movsd %xmm0, -56(%rbp)   # alpha
    movsd %xmm1, -64(%rbp)   # beta

    # Save integer/pointer arguments
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8,  %r15          # tmp
    movq %r9,  %r11          # A
    movq 8(%rbp),  %r10      # B
    movq 16(%rbp), %r9       # C
    movq 24(%rbp), %r8       # D

    # Precompute byte strides
    movq %r12, %rax
    salq $3, %rax             # rax = nj * 8
    movq %rax, -72(%rbp)     # stride_nj

    movq %r14, %rax
    salq $3, %rax             # rax = nl * 8
    movq %rax, -80(%rbp)     # stride_nl

    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A: ni x nk (row-major), B: nk x nj (row-major), tmp: ni x nj
    # ============================================================
    xorq %rsi, %rsi            # i = 0
.Lp1_i:
    xorq %rdi, %rdi            # j = 0
.Lp1_j:
    # rax = &A[i][0] = A + i*nk*8
    movq %rsi, %rax
    imulq %r13, %rax           # rax = i * nk
    salq $3, %rax              # rax = i * nk * 8
    leaq (%r11, %rax), %rax   # rax = &A[i][0]

    # rcx = &B[0][j] = B + j*8
    leaq (%r10, %rdi, 8), %rcx

    # Inner dot-product loop over k
    xorps %xmm0, %xmm0         # sum = 0.0
    movq %r13, %rdx            # k count = nk
.Lp1_k:
    movsd (%rax), %xmm1        # A[i][k]
    movsd (%rcx), %xmm2        # B[k][j]
    mulsd %xmm2, %xmm1         # product
    addsd %xmm1, %xmm0         # sum += product
    addq $8, %rax              # advance to next A element
    addq -72(%rbp), %rcx      # advance to next B row (nj*8 bytes)
    decq %rdx
    jnz .Lp1_k

    # tmp[i][j] = alpha * sum
    movsd -56(%rbp), %xmm1    # alpha
    mulsd %xmm1, %xmm0         # alpha * sum

    # Store to tmp[i*nj + j]
    movq %rsi, %rax
    imulq %r12, %rax           # rax = i * nj
    addq %rdi, %rax            # rax = i * nj + j
    salq $3, %rax              # rax = (i*nj + j) * 8
    movsd %xmm0, (%r15, %rax)  # tmp[i][j] = alpha*sum

    incq %rdi
    cmpq %r12, %rdi
    jl .Lp1_j

    incq %rsi
    cmpq %rbx, %rsi
    jl .Lp1_i

    # ============================================================
    # Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    # ============================================================
    xorq %rsi, %rsi            # i = 0
.Lp2_i:
    xorq %rdi, %rdi            # j = 0
.Lp2_j:
    # rax = &tmp[i][0] = tmp + i*nj*8
    movq %rsi, %rax
    imulq %r12, %rax           # rax = i * nj
    salq $3, %rax              # rax = i * nj * 8
    leaq (%r15, %rax), %rax   # rax = &tmp[i][0]

    # rcx = &C[0][j] = C + j*8
    leaq (%r9, %rdi, 8), %rcx

    # Inner dot-product loop over k (k ranges 0..nj-1)
    xorps %xmm0, %xmm0         # sum = 0.0
    movq %r12, %rdx            # k count = nj
.Lp2_k:
    movsd (%rax), %xmm1        # tmp[i][k]
    movsd (%rcx), %xmm2        # C[k][j]
    mulsd %xmm2, %xmm1         # product
    addsd %xmm1, %xmm0         # sum += product
    addq $8, %rax              # advance to next tmp element
    addq -80(%rbp), %rcx      # advance to next C row (nl*8 bytes)
    decq %rdx
    jnz .Lp2_k

    # D[i][j] = beta * D[i][j] + sum
    movq %rsi, %rax
    imulq %r14, %rax           # rax = i * nl
    addq %rdi, %rax            # rax = i * nl + j
    salq $3, %rax              # rax = (i*nl + j) * 8
    leaq (%r8, %rax), %rax    # rax = &D[i][j]

    movsd -64(%rbp), %xmm1    # beta
    movsd (%rax), %xmm2        # D[i][j]
    mulsd %xmm1, %xmm2         # beta * D[i][j]
    addsd %xmm0, %xmm2         # + sum
    movsd %xmm2, (%rax)        # D[i][j] = result

    incq %rdi
    cmpq %r14, %rdi
    jl .Lp2_j

    incq %rsi
    cmpq %rbx, %rsi
    jl .Lp2_i

    # Epilogue
    addq $48, %rsp
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
