# mm3: computes three matrix multiplications
# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
#
# System V AMD64 ABI:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E
#   [%rsp+0] = A
#   [%rsp+8] = B
#   [%rsp+16] = F
#   [%rsp+24] = C
#   [%rsp+32] = D
#   [%rsp+40] = G

.text
.globl mm3
.type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8

    # Allocate space for 12 locals (ni,nj,nk,nl,nm,E,A,B,F,C,D,G) = 96 bytes
    subq $96, %rsp

    # Store all arguments on the stack
    # Layout from %rsp:
    # 0(%rsp)  = ni
    # 8(%rsp)  = nj
    # 16(%rsp) = nk
    # 24(%rsp) = nl
    # 32(%rsp) = nm
    # 40(%rsp) = E
    # 48(%rsp) = A
    # 56(%rsp) = B
    # 64(%rsp) = F
    # 72(%rsp) = C
    # 80(%rsp) = D
    # 88(%rsp) = G

    movq %rdi, 0(%rsp)    # ni
    movq %rsi, 8(%rsp)    # nj
    movq %rdx, 16(%rsp)   # nk
    movq %rcx, 24(%rsp)   # nl
    movq %r8, 32(%rsp)    # nm
    movq %r9, 40(%rsp)    # E

    # At entry, the stack had A at [rsp], B at [rsp+8], etc.
    # We pushed 9 registers (72 bytes) and subtracted 96 bytes.
    # So original rsp = current rsp + 72 + 96 = current rsp + 168

    # Access arguments that were on the stack before our pushes.
    # At the point of entry, the stack layout (from original %rsp) was:
    #   [%rsp+0]  = A
    #   [%rsp+8]  = B
    #   [%rsp+16] = F
    #   [%rsp+24] = C
    #   [%rsp+32] = D
    #   [%rsp+40] = G
    #
    # After 9 pushes (72 bytes) and subq $96, the current %rsp points to
    # original_rsp - 168. So original_rsp = current_rsp + 168.
    # Thus A is at [%rsp + 168], B at [%rsp + 176], etc.

    movq 168(%rsp), 48(%rsp)   # A
    movq 176(%rsp), 56(%rsp)   # B
    movq 184(%rsp), 64(%rsp)   # F
    movq 192(%rsp), 72(%rsp)   # C
    movq 200(%rsp), 80(%rsp)   # D
    movq 208(%rsp), 88(%rsp)   # G

    # =========================================================================
    # Part 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    #
    # for i = 0 to ni-1:
    #   for j = 0 to nj-1:
    #     sum = 0
    #     for k = 0 to nk-1:
    #       sum += A[i*nk + k] * B[k*nj + j]
    #     E[i*nj + j] = sum

    movq 0(%rsp), %r15    # ni
    movq 8(%rsp), %rax    # nj
    movq 16(%rsp), %rcx   # nk

    movq 48(%rsp), %r14   # A
    movq 56(%rsp), %r13   # B
    movq 40(%rsp), %r12   # E

    testq %r15, %r15
    jz .skip_mat1
    testq %rax, %rax
    jz .skip_mat1
    testq %rcx, %rcx
    jz .skip_mat1

    xorq %rbx, %rbx       # i = 0

.L_mat1_i:
    cmpq %r15, %rbx
    je .skip_mat1
    xorq %r8, %r8         # j = 0

    # A row base = A + i*nk
    movq %rbx, %r11
    imulq %rcx, %r11
    leaq (%r14, %r11, 8), %r11   # %r11 = A + i*nk*8

    # E row base = E + i*nj
    movq %rbx, %r10
    imulq %rax, %r10
    leaq (%r12, %r10, 8), %r10   # %r10 = E + i*nj*8

.L_mat1_j:
    cmpq %rax, %r8
    je .mat1_i_next

    # B column base = B + j, step by nj*8
    leaq (%r13, %r8, 8), %rdx    # %rdx = B + j*8

    xorpd %xmm0, %xmm0        # sum = 0.0
    xorq %r9, %r9             # k = 0

.L_mat1_k:
    cmpq %rcx, %r9
    je .mat1_k_done

    movsd (%r11), %xmm1       # A[i][k]
    movsd (%rdx), %xmm2       # B[k][j]
    mulsd %xmm1, %xmm2        # product
    addsd %xmm2, %xmm0        # sum += product

    addq $8, %r11             # next A element
    leaq (%rdx, %rax, 8), %rdx  # next B element: rdx += nj*8
    incq %r9
    jmp .L_mat1_k
.mat1_k_done:
    movsd %xmm0, (%r10, %r8, 8)  # E[i][j] = sum

    incq %r8
    jmp .L_mat1_j
.mat1_i_next:
    incq %rbx
    jmp .L_mat1_i
.skip_mat1:

    # =========================================================================
    # Part 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    #
    # for i = 0 to nj-1:
    #   for j = 0 to nl-1:
    #     sum = 0
    #     for k = 0 to nm-1:
    #       sum += C[i*nm + k] * D[k*nl + j]
    #     F[i*nl + j] = sum

    movq 8(%rsp), %r15    # nj
    movq 24(%rsp), %rax   # nl
    movq 32(%rsp), %rcx   # nm

    movq 72(%rsp), %r14   # C
    movq 80(%rsp), %r13   # D
    movq 64(%rsp), %r12   # F

    testq %r15, %r15
    jz .skip_mat2
    testq %rax, %rax
    jz .skip_mat2
    testq %rcx, %rcx
    jz .skip_mat2

    xorq %rbx, %rbx       # i = 0

.L_mat2_i:
    cmpq %r15, %rbx
    je .skip_mat2
    xorq %r8, %r8         # j = 0

    # C row base = C + i*nm
    movq %rbx, %r11
    imulq %rcx, %r11
    leaq (%r14, %r11, 8), %r11   # %r11 = C + i*nm*8

    # F row base = F + i*nl
    movq %rbx, %r10
    imulq %rax, %r10
    leaq (%r12, %r10, 8), %r10   # %r10 = F + i*nl*8

.L_mat2_j:
    cmpq %rax, %r8
    je .mat2_i_next

    # D column base = D + j, step by nl*8
    leaq (%r13, %r8, 8), %rdx    # %rdx = D + j*8

    xorpd %xmm0, %xmm0        # sum = 0.0
    xorq %r9, %r9             # k = 0

.L_mat2_k:
    cmpq %rcx, %r9
    je .mat2_k_done2

    movsd (%r11), %xmm1       # C[i][k]
    movsd (%rdx), %xmm2       # D[k][j]
    mulsd %xmm1, %xmm2        # product
    addsd %xmm2, %xmm0        # sum += product

    addq $8, %r11             # next C element
    leaq (%rdx, %rax, 8), %rdx  # next D element: rdx += nl*8
    incq %r9
    jmp .L_mat2_k
.mat2_k_done2:
    movsd %xmm0, (%r10, %r8, 8)  # F[i][j] = sum

    incq %r8
    jmp .L_mat2_j
.mat2_i_next:
    incq %rbx
    jmp .L_mat2_i
.skip_mat2:

    # =========================================================================
    # Part 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    #
    # for i = 0 to ni-1:
    #   for j = 0 to nl-1:
    #     sum = 0
    #     for k = 0 to nj-1:
    #       sum += E[i*nj + k] * F[k*nl + j]
    #     G[i*nl + j] = sum

    movq 0(%rsp), %r15    # ni
    movq 24(%rsp), %rax   # nl
    movq 8(%rsp), %rcx    # nj (inner dimension)

    movq 40(%rsp), %r14   # E
    movq 64(%rsp), %r13   # F
    movq 88(%rsp), %r12   # G

    testq %r15, %r15
    jz .skip_mat3
    testq %rax, %rax
    jz .skip_mat3
    testq %rcx, %rcx
    jz .skip_mat3

    xorq %rbx, %rbx       # i = 0

.L_mat3_i:
    cmpq %r15, %rbx
    je .skip_mat3
    xorq %r8, %r8         # j = 0

    # E row base = E + i*nj
    movq %rbx, %r11
    imulq %rcx, %r11
    leaq (%r14, %r11, 8), %r11   # %r11 = E + i*nj*8

    # G row base = G + i*nl
    movq %rbx, %r10
    imulq %rax, %r10
    leaq (%r12, %r10, 8), %r10   # %r10 = G + i*nl*8

.L_mat3_j:
    cmpq %rax, %r8
    je .mat3_i_next

    # F column base = F + j, step by nl*8
    leaq (%r13, %r8, 8), %rdx    # %rdx = F + j*8

    xorpd %xmm0, %xmm0        # sum = 0.0
    xorq %r9, %r9             # k = 0

.L_mat3_k:
    cmpq %rcx, %r9
    je .mat3_k_done3

    movsd (%r11), %xmm1       # E[i][k]
    movsd (%rdx), %xmm2       # F[k][j]
    mulsd %xmm1, %xmm2        # product
    addsd %xmm2, %xmm0        # sum += product

    addq $8, %r11             # next E element
    leaq (%rdx, %rax, 8), %rdx  # next F element: rdx += nl*8
    incq %r9
    jmp .L_mat3_k
.mat3_k_done3:
    movsd %xmm0, (%r10, %r8, 8)  # G[i][j] = sum

    incq %r8
    jmp .L_mat3_j
.mat3_i_next:
    incq %rbx
    jmp .L_mat3_i
.skip_mat3:

    # Epilogue - restore registers and return
    addq $96, %rsp
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size mm3, .-mm3
