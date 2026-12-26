.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments into callee-saved registers
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E
    movq %rdi, %rbx      # ni
    movq %rsi, %rbp      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8,  %r14      # nm
    movq %r9,  %r15      # E

    # ============================================================
    # First multiplication: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ------------------------------------------------------------
    # Load A and B from stack (7th and 8th arguments)
    movq 56(%rsp), %r8     # A
    movq 64(%rsp), %r9     # B

    # nj_vec = nj & -4 (for vector loop limit)
    movq %rbp, %rcx
    andq $-4, %rcx

.L_i_loop1:
    cmpq %rbx, %rdi        # i < ni?
    jge .L_i_loop1_end

    # Zero row i of E (vector + scalar)
    vxorpd %ymm0, %ymm0, %ymm0          # zero vector
    movq %rdi, %r10
    imulq %rbp, %r10                    # r10 = i * nj
    addq %r15, %r10                     # r10 = E + i*nj
    xorq %rdx, %rdx                     # j = 0
.L_zero_vec1:
    cmpq %rcx, %rdx
    jge .L_zero_scalar1
    vmovupd %ymm0, (%r10,%rdx,8)
    addq $4, %rdx
    jmp .L_zero_vec1
.L_zero_scalar1:
    cmpq %rbp, %rdx
    jge .L_zero_done1
    movq $0, (%r10,%rdx,8)
    incq %rdx
    jmp .L_zero_scalar1
.L_zero_done1:

    # k loop
    xorq %rsi, %rsi
.L_k_loop1:
    cmpq %r12, %rsi        # k < nk?
    jge .L_k_loop1_end

    # Load a = A[i*nk + k] and broadcast
    movq %rdi, %r10
    imulq %r12, %r10                    # i * nk
    addq %rsi, %r10                     # i*nk + k
    salq $3, %r10                       # *8
    vmovsd (%r8,%r10), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Addresses for E row and B row
    movq %rdi, %r10
    imulq %rbp, %r10                    # i * nj
    addq %r15, %r10                     # E + i*nj
    movq %rsi, %r11
    imulq %rbp, %r11                    # k * nj
    addq %r9, %r11                      # B + k*nj

    # j loop (vectorized)
    xorq %rdx, %rdx
.L_j_vec1:
    cmpq %rcx, %rdx
    jge .L_j_scalar1
    vmovupd (%r11,%rdx,8), %ymm1        # load B vector
    vmovupd (%r10,%rdx,8), %ymm2        # load E vector
    vmulpd %ymm0, %ymm1, %ymm1          # ymm1 = a * B_vec
    vaddpd %ymm1, %ymm2, %ymm2          # ymm2 = E_vec + ymm1
    vmovupd %ymm2, (%r10,%rdx,8)        # store E vector
    addq $4, %rdx
    jmp .L_j_vec1
.L_j_scalar1:
    cmpq %rbp, %rdx
    jge .L_j_end1
    movsd (%r11,%rdx,8), %xmm1          # load B scalar
    mulsd %xmm0, %xmm1                  # xmm1 *= a
    addsd (%r10,%rdx,8), %xmm1          # xmm1 += E scalar
    movsd %xmm1, (%r10,%rdx,8)          # store E scalar
    incq %rdx
    jmp .L_j_scalar1
.L_j_end1:

    incq %rsi
    jmp .L_k_loop1
.L_k_loop1_end:

    incq %rdi
    jmp .L_i_loop1
.L_i_loop1_end:

    # ============================================================
    # Second multiplication: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ------------------------------------------------------------
    # Load C, D, F from stack (10th, 11th, 9th arguments)
    movq 80(%rsp), %r8     # C
    movq 88(%rsp), %r9     # D
    movq 72(%rsp), %r12    # F (store in r12)

    # nl_vec = nl & -4
    movq %r13, %rcx
    andq $-4, %rcx

.L_i_loop2:
    cmpq %rbp, %rdi        # i < nj?
    jge .L_i_loop2_end

    # Zero row i of F
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %r10
    imulq %r13, %r10                    # i * nl
    addq %r12, %r10                     # F + i*nl
    xorq %rdx, %rdx
.L_zero_vec2:
    cmpq %rcx, %rdx
    jge .L_zero_scalar2
    vmovupd %ymm0, (%r10,%rdx,8)
    addq $4, %rdx
    jmp .L_zero_vec2
.L_zero_scalar2:
    cmpq %r13, %rdx
    jge .L_zero_done2
    movq $0, (%r10,%rdx,8)
    incq %rdx
    jmp .L_zero_scalar2
.L_zero_done2:

    # k loop
    xorq %rsi, %rsi
.L_k_loop2:
    cmpq %r14, %rsi        # k < nm?
    jge .L_k_loop2_end

    # Load c = C[i*nm + k] and broadcast
    movq %rdi, %r10
    imulq %r14, %r10                    # i * nm
    addq %rsi, %r10                     # i*nm + k
    salq $3, %r10
    vmovsd (%r8,%r10), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Addresses for F row and D row
    movq %rdi, %r10
    imulq %r13, %r10                    # i * nl
    addq %r12, %r10                     # F + i*nl
    movq %rsi, %r11
    imulq %r13, %r11                    # k * nl
    addq %r9, %r11                      # D + k*nl

    # j loop (vectorized)
    xorq %rdx, %rdx
.L_j_vec2:
    cmpq %rcx, %rdx
    jge .L_j_scalar2
    vmovupd (%r11,%rdx,8), %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdx,8)
    addq $4, %rdx
    jmp .L_j_vec2
.L_j_scalar2:
    cmpq %r13, %rdx
    jge .L_j_end2
    movsd (%r11,%rdx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r10,%rdx,8), %xmm1
    movsd %xmm1, (%r10,%rdx,8)
    incq %rdx
    jmp .L_j_scalar2
.L_j_end2:

    incq %rsi
    jmp .L_k_loop2
.L_k_loop2_end:

    incq %rdi
    jmp .L_i_loop2
.L_i_loop2_end:

    # ============================================================
    # Third multiplication: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ------------------------------------------------------------
    # Load G from stack (12th argument)
    movq 96(%rsp), %r8     # G

    # nl_vec already in %rcx
    vxorpd %ymm0, %ymm0, %ymm0

.L_i_loop3:
    cmpq %rbx, %rdi        # i < ni?
    jge .L_i_loop3_end

    # Zero row i of G
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %r10
    imulq %r13, %r10                    # i * nl
    addq %r8, %r10                      # G + i*nl
    xorq %rdx, %rdx
.L_zero_vec3:
    cmpq %rcx, %rdx
    jge .L_zero_scalar3
    vmovupd %ymm0, (%r10,%rdx,8)
    addq $4, %rdx
    jmp .L_zero_vec3
.L_zero_scalar3:
    cmpq %r13, %rdx
    jge .L_zero_done3
    movq $0, (%r10,%rdx,8)
    incq %rdx
    jmp .L_zero_scalar3
.L_zero_done3:

    # k loop
    xorq %rsi, %rsi
.L_k_loop3:
    cmpq %rbp, %rsi        # k < nj?
    jge .L_k_loop3_end

    # Load e = E[i*nj + k] and broadcast
    movq %rdi, %r10
    imulq %rbp, %r10                    # i * nj
    addq %rsi, %r10                     # i*nj + k
    salq $3, %r10
    vmovsd (%r15,%r10), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Addresses for G row and F row
    movq %rdi, %r10
    imulq %r13, %r10                    # i * nl
    addq %r8, %r10                      # G + i*nl
    movq %rsi, %r11
    imulq %r13, %r11                    # k * nl
    addq %r12, %r11                     # F + k*nl

    # j loop (vectorized)
    xorq %rdx, %rdx
.L_j_vec3:
    cmpq %rcx, %rdx
    jge .L_j_scalar3
    vmovupd (%r11,%rdx,8), %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdx,8)
    addq $4, %rdx
    jmp .L_j_vec3
.L_j_scalar3:
    cmpq %r13, %rdx
    jge .L_j_end3
    movsd (%r11,%rdx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r10,%rdx,8), %xmm1
    movsd %xmm1, (%r10,%rdx,8)
    incq %rdx
    jmp .L_j_scalar3
.L_j_end3:

    incq %rsi
    jmp .L_k_loop3
.L_k_loop3_end:

    incq %rdi
    jmp .L_i_loop3
.L_i_loop3_end:

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
