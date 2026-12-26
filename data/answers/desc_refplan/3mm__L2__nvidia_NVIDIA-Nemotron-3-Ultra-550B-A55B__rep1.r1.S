.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack layout after pushes (rsp relative):
    #  0: rbx,  8: rbp, 16: r12, 24: r13, 32: r14, 40: r15
    # 48: return address
    # 56: A, 64: B, 72: F, 80: C, 88: D, 96: G
    # Registers on entry:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # ------------------------------------------------------------------
    # 1) E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    #    p = ni (rdi), r = nk (rdx), q = nj (rsi)
    #    Y = A (56(%rsp)), Z = B (64(%rsp)), X = E (r9)
    # ------------------------------------------------------------------
    movq    56(%rsp), %r14          # r14 = A (Y base)
    movq    64(%rsp), %r12          # r12 = B (Z base)
    movq    %r9, %r13               # r13 = E (X base)
    movq    %rsi, %r10              # r10 = nj
    andq    $-4, %r10               # r10 = nj & -4 (vector loop limit)
    xorq    %rbx, %rbx              # i = 0
.Lmul1_i_loop:
    # Zero row i of E
    vxorps  %ymm1, %ymm1, %ymm1     # ymm1 = 0
    xorq    %rax, %rax              # j = 0
    jmp     .Lmul1_zero_vec_check
.Lmul1_zero_vec_loop:
    vmovupd %ymm1, (%r13,%rax,8)    # store 4 zeros
    addq    $4, %rax
.Lmul1_zero_vec_check:
    cmpq    %r10, %rax
    jl      .Lmul1_zero_vec_loop
.Lmul1_zero_scalar:
    cmpq    %rsi, %rax              # compare with nj
    jge     .Lmul1_zero_done
    vmovsd  %xmm1, (%r13,%rax,8)    # store scalar zero
    incq    %rax
    jmp     .Lmul1_zero_scalar
.Lmul1_zero_done:

    # Inner loop over k
    movq    %r12, %r15              # r15 = current row of Z (starts at B)
    xorq    %rbp, %rbp              # k = 0
.Lmul1_k_loop:
    vbroadcastsd (%r14,%rbp,8), %ymm0   # broadcast A[i][k]
    xorq    %rax, %rax                  # j = 0
    jmp     .Lmul1_vec_check
.Lmul1_vec_loop:
    vmovupd (%r15,%rax,8), %ymm1        # load B[k][j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm2         # multiply
    vmovupd (%r13,%rax,8), %ymm1        # load E[i][j:j+3]
    vaddpd  %ymm2, %ymm1, %ymm1         # accumulate
    vmovupd %ymm1, (%r13,%rax,8)        # store back
    addq    $4, %rax
.Lmul1_vec_check:
    cmpq    %r10, %rax
    jl      .Lmul1_vec_loop
.Lmul1_scalar_loop:
    cmpq    %rsi, %rax
    jge     .Lmul1_scalar_done
    vmovsd  (%r15,%rax,8), %xmm1        # load B[k][j]
    vmulsd  %xmm0, %xmm1, %xmm1         # multiply by broadcast scalar
    vmovsd  (%r13,%rax,8), %xmm2        # load E[i][j]
    vaddsd  %xmm1, %xmm2, %xmm2         # accumulate
    vmovsd  %xmm2, (%r13,%rax,8)        # store back
    incq    %rax
    jmp     .Lmul1_scalar_loop
.Lmul1_scalar_done:
    leaq    (%r15,%rsi,8), %r15         # r15 += 8*nj (next row of B)
    incq    %rbp
    cmpq    %rdx, %rbp
    jl      .Lmul1_k_loop

    # Advance to next row of E and A
    leaq    (%r13,%rsi,8), %r13         # r13 += 8*nj
    leaq    (%r14,%rdx,8), %r14         # r14 += 8*nk
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lmul1_i_loop

    # ------------------------------------------------------------------
    # 2) F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    #    p = nj (rsi), r = nm (r8), q = nl (rcx)
    #    Y = C (80(%rsp)), Z = D (88(%rsp)), X = F (72(%rsp))
    # ------------------------------------------------------------------
    movq    80(%rsp), %r14          # r14 = C
    movq    88(%rsp), %r12          # r12 = D
    movq    72(%rsp), %r13          # r13 = F
    movq    %rcx, %r10              # r10 = nl
    andq    $-4, %r10               # r10 = nl & -4
    xorq    %rbx, %rbx              # i = 0
.Lmul2_i_loop:
    vxorps  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax
    jmp     .Lmul2_zero_vec_check
.Lmul2_zero_vec_loop:
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
.Lmul2_zero_vec_check:
    cmpq    %r10, %rax
    jl      .Lmul2_zero_vec_loop
.Lmul2_zero_scalar:
    cmpq    %rcx, %rax
    jge     .Lmul2_zero_done
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmul2_zero_scalar
.Lmul2_zero_done:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.Lmul2_k_loop:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
    jmp     .Lmul2_vec_check
.Lmul2_vec_loop:
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
.Lmul2_vec_check:
    cmpq    %r10, %rax
    jl      .Lmul2_vec_loop
.Lmul2_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lmul2_scalar_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmul2_scalar_loop
.Lmul2_scalar_done:
    leaq    (%r15,%rcx,8), %r15
    incq    %rbp
    cmpq    %r8, %rbp
    jl      .Lmul2_k_loop

    leaq    (%r13,%rcx,8), %r13
    leaq    (%r14,%r8,8), %r14
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lmul2_i_loop

    # ------------------------------------------------------------------
    # 3) G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    #    p = ni (rdi), r = nj (rsi), q = nl (rcx)
    #    Y = E (r9), Z = F (72(%rsp)), X = G (96(%rsp))
    # ------------------------------------------------------------------
    movq    %r9, %r14               # r14 = E
    movq    72(%rsp), %r12          # r12 = F
    movq    96(%rsp), %r13          # r13 = G
    movq    %rcx, %r10              # r10 = nl
    andq    $-4, %r10
    xorq    %rbx, %rbx
.Lmul3_i_loop:
    vxorps  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax
    jmp     .Lmul3_zero_vec_check
.Lmul3_zero_vec_loop:
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
.Lmul3_zero_vec_check:
    cmpq    %r10, %rax
    jl      .Lmul3_zero_vec_loop
.Lmul3_zero_scalar:
    cmpq    %rcx, %rax
    jge     .Lmul3_zero_done
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmul3_zero_scalar
.Lmul3_zero_done:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.Lmul3_k_loop:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
    jmp     .Lmul3_vec_check
.Lmul3_vec_loop:
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
.Lmul3_vec_check:
    cmpq    %r10, %rax
    jl      .Lmul3_vec_loop
.Lmul3_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lmul3_scalar_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmul3_scalar_loop
.Lmul3_scalar_done:
    leaq    (%r15,%rcx,8), %r15
    incq    %rbp
    cmpq    %rsi, %rbp
    jl      .Lmul3_k_loop

    leaq    (%r13,%rcx,8), %r13
    leaq    (%r14,%rsi,8), %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lmul3_i_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
.size mm3, .-mm3
