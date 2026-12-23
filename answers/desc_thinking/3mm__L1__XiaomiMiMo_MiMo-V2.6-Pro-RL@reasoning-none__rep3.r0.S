    .text
    .globl mm3
    .type mm3, @function
mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack arguments (nl, nm, E, A, B, F, C, D, G)
    # E = 8(%rsp)   A = 16(%rsp)   B = 24(%rsp)
    # F = 32(%rsp)  C = 40(%rsp)   D = 48(%rsp)   G = 56(%rsp)
    # Total regs used:
    # rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm
    # r9 (scratch)
    # rbx, rbp, r12-r15 callee saved

    # Stack frame: we use stack args at offsets 8..56(%rsp) after pushes.
    # Offsets after 6 pushes: E at 8(%rsp) etc.

    # ------------------------------------------------------------------
    # PHASE 1: E = A * B
    #   A is ni x nk, B is nk x nj, E is ni x nj
    # ------------------------------------------------------------------
    movq 8(%rsp), %r12          # r12 = E
    movq 16(%rsp), %r13         # r13 = A
    movq 24(%rsp), %r14         # r14 = B

    xorq %r15, %r15             # i = 0
.Lphase1_i:
    cmpq %rdi, %r15
    jge .Lphase1_done

    # for each i: zero row of E
    movq %r12, %r9              # r9 = &E[i][0]
    movq %rsi, %rbx             # rbx = nj
.Lphase1_zero:
    testq %rbx, %rbx
    jz .Lphase1_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
.Lphase1_zero_vec:
    cmpq $4, %rbx
    jl .Lphase1_zero_tail
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    subq $4, %rbx
    jmp .Lphase1_zero_vec
.Lphase1_zero_tail:
    vmovsd %xmm0, (%r9)
    addq $8, %r9
    subq $1, %rbx
    jmp .Lphase1_zero
.Lphase1_zero_done:

    # Now accumulate: for k in 0..nk-1: for j in 0..nj-1: E[i][j] += A[i][k]*B[k][j]
    xorq %rbx, %rbx             # k = 0
.Lphase1_k:
    cmpq %rdx, %rbx
    jge .Lphase1_k_done

    # load a = A[i][k]
    imulq %rdx, %r15, %r9       # r9 = i*nk
    addq %rbx, %r9              # r9 = i*nk + k
    vmovsd 0(%r13, %r9, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %r12, %r9              # r9 = &E[i][0]
    movq %r14, %rbp             # rbp = &B[k][0] = B + k*nj
    imulq %rsi, %rbx, %rax      # rax = k*nj
    leaq (%r14, %rax, 8), %rbp  # rbp = &B[k][0]

    movq %rsi, %rax             # rax = nj  (remaining)
.Lphase1_j:
    testq %rax, %rax
    jz .Lphase1_j_done
    cmpq $4, %rax
    jl .Lphase1_j_tail
    vmovupd 0(%rbp), %ymm1
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd 0(%r9), %ymm1, %ymm1
    vmovupd %ymm1, 0(%r9)
    addq $32, %r9
    addq $32, %rbp
    subq $4, %rax
    jmp .Lphase1_j
.Lphase1_j_tail:
    vmovsd 0(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd 0(%r9), %xmm1, %xmm1
    vmovsd %xmm1, 0(%r9)
    addq $8, %r9
    addq $8, %rbp
    subq $1, %rax
    jmp .Lphase1_j
.Lphase1_j_done:
    addq $1, %rbx
    jmp .Lphase1_k
.Lphase1_k_done:
    addq $1, %r15
    jmp .Lphase1_i
.Lphase1_done:

    # ------------------------------------------------------------------
    # PHASE 2: F = C * D
    #   C is nj x nm, D is nm x nl, F is nj x nl
    # ------------------------------------------------------------------
    movq 32(%rsp), %r12         # r12 = F
    movq 40(%rsp), %r13         # r13 = C
    movq 48(%rsp), %r14         # r14 = D

    xorq %r15, %r15             # i = 0
.Lphase2_i:
    cmpq %r15, %rsi             # i < nj
    jle .Lphase2_done

    # zero row of F  (width nl)
    movq %r12, %r9
    movq %rcx, %rbx             # rbx = nl
.Lphase2_zero:
    testq %rbx, %rbx
    jz .Lphase2_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
.Lphase2_zero_vec:
    cmpq $4, %rbx
    jl .Lphase2_zero_tail
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    subq $4, %rbx
    jmp .Lphase2_zero_vec
.Lphase2_zero_tail:
    vmovsd %xmm0, (%r9)
    addq $8, %r9
    subq $1, %rbx
    jmp .Lphase2_zero
.Lphase2_zero_done:

    xorq %rbx, %rbx             # k = 0
.Lphase2_k:
    cmpq %rbx, %r8              # k < nm
    jle .Lphase2_k_done

    # a = C[i][k]
    imulq %r8, %r15, %r9        # r9 = i*nm
    addq %rbx, %r9
    vmovsd 0(%r13, %r9, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %r12, %r9              # &F[i][0]
    imulq %rcx, %rbx, %rax      # rax = k*nl
    leaq (%r14, %rax, 8), %rbp  # &D[k][0]

    movq %rcx, %rax             # rax = nl
.Lphase2_j:
    testq %rax, %rax
    jz .Lphase2_j_done
    cmpq $4, %rax
    jl .Lphase2_j_tail
    vmovupd 0(%rbp), %ymm1
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd 0(%r9), %ymm1, %ymm1
    vmovupd %ymm1, 0(%r9)
    addq $32, %r9
    addq $32, %rbp
    subq $4, %rax
    jmp .Lphase2_j
.Lphase2_j_tail:
    vmovsd 0(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd 0(%r9), %xmm1, %xmm1
    vmovsd %xmm1, 0(%r9)
    addq $8, %r9
    addq $8, %rbp
    subq $1, %rax
    jmp .Lphase2_j
.Lphase2_j_done:
    addq $1, %rbx
    jmp .Lphase2_k
.Lphase2_k_done:
    addq $1, %r15
    jmp .Lphase2_i
.Lphase2_done:

    # ------------------------------------------------------------------
    # PHASE 3: G = E * F
    #   E is ni x nj, F is nj x nl, G is ni x nl
    # ------------------------------------------------------------------
    movq 56(%rsp), %r12         # r12 = G
    movq 8(%rsp), %r13          # r13 = E
    movq 32(%rsp), %r14         # r14 = F

    xorq %r15, %r15             # i = 0
.Lphase3_i:
    cmpq %r15, %rdi             # i < ni
    jle .Lphase3_done

    # zero row of G  (width nl)
    movq %r12, %r9
    movq %rcx, %rbx
.Lphase3_zero:
    testq %rbx, %rbx
    jz .Lphase3_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
.Lphase3_zero_vec:
    cmpq $4, %rbx
    jl .Lphase3_zero_tail
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    subq $4, %rbx
    jmp .Lphase3_zero_vec
.Lphase3_zero_tail:
    vmovsd %xmm0, (%r9)
    addq $8, %r9
    subq $1, %rbx
    jmp .Lphase3_zero
.Lphase3_zero_done:

    xorq %rbx, %rbx             # k = 0
.Lphase3_k:
    cmpq %rbx, %rsi             # k < nj
    jle .Lphase3_k_done

    # a = E[i][k]
    imulq %rsi, %r15, %r9       # r9 = i*nj
    addq %rbx, %r9
    vmovsd 0(%r13, %r9, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %r12, %r9              # &G[i][0]
    imulq %rcx, %rbx, %rax      # rax = k*nl
    leaq (%r14, %rax, 8), %rbp  # &F[k][0]

    movq %rcx, %rax
.Lphase3_j:
    testq %rax, %rax
    jz .Lphase3_j_done
    cmpq $4, %rax
    jl .Lphase3_j_tail
    vmovupd 0(%rbp), %ymm1
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd 0(%r9), %ymm1, %ymm1
    vmovupd %ymm1, 0(%r9)
    addq $32, %r9
    addq $32, %rbp
    subq $4, %rax
    jmp .Lphase3_j
.Lphase3_j_tail:
    vmovsd 0(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd 0(%r9), %xmm1, %xmm1
    vmovsd %xmm1, 0(%r9)
    addq $8, %r9
    addq $8, %rbp
    subq $1, %rax
    jmp .Lphase3_j
.Lphase3_j_done:
    addq $1, %rbx
    jmp .Lphase3_k
.Lphase3_k_done:
    addq $1, %r15
    jmp .Lphase3_i
.Lphase3_done:

    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
