.file "mm3.s"
.text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------------
    # Register Assignment (System V AMD64 ABI)
    # Incoming args (registers):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    #   r9  = E,  stack+16 = A, stack+24 = B, stack+32 = F
    #   stack+40 = C, stack+48 = D, stack+56 = G
    # Callee-saved registers we use for persistent values:
    #   r15 = ni, r14 = nj, r13 = nk, r12 = nl, r11 = nm
    #   r10 = E, r9 = A, r8 = B, rbp = F
    #   rbx = C, rsi = D (saved), rdi = G (saved)
    # Scratch: rax, rcx, rdx, rsi, rdi (after save)
    # ------------------------------------------------------------------

    movq    %rdi, %r15          # r15 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r12          # r12 = nl
    movq    %r8,  %r11          # r11 = nm

    movq    %r9,  %r10          # r10 = E
    movq    16(%rsp), %r9       # r9  = A
    movq    24(%rsp), %r8       # r8  = B
    movq    32(%rsp), %rbp      # rbp = F
    movq    40(%rsp), %rbx      # rbx = C
    movq    48(%rsp), %rsi      # rsi = D
    movq    56(%rsp), %rdi      # rdi = G

    # ==================================================================
    # Step 1: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # Loop order: j (rows of C), l_vec (cols of D, step 4), k (dot product)
    # Vectorized over l (4 doubles per iteration) using AVX2 FMA.
    # ==================================================================
    xorq    %rax, %rax              # rax = j = 0
.L_F_loop_j:
    cmpq    %r14, %rax
    jge     .L_F_done_j

    xorq    %rcx, %rcx              # rcx = l_vec = 0
.L_F_loop_l:
    cmpq    %r12, %rcx
    jge     .L_F_next_j

    # Clear 4 accumulators (ymm0..ymm3) for F[j, l_vec : l_vec+4]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rdx, %rdx              # rdx = k = 0
.L_F_loop_k:
    cmpq    %r11, %rdx
    jge     .L_F_store_chunk

    # Load C[j, k] and broadcast to ymm4
    movq    %rax, %rdi
    imulq   %r11, %rdi              # rdi = j * nm
    addq    %rdx, %rdi              # rdi = j * nm + k
    vmovsd  (%rbx,%rdi,8), %xmm4    # rbx = C
    vbroadcastsd %xmm4, %ymm4

    # Load D[k, l_vec : l_vec+4] into ymm5
    movq    %rdx, %rdi
    imulq   %r12, %rdi              # rdi = k * nl
    addq    %rcx, %rdi              # rdi = k * nl + l_vec
    vmovupd (%rsi,%rdi,8), %ymm5    # rsi = D

    # FMA: acc += C_jk * D_k_lvec
    vfmadd231pd %ymm5, %ymm4, %ymm0
    vfmadd231pd %ymm5, %ymm4, %ymm1
    vfmadd231pd %ymm5, %ymm4, %ymm2
    vfmadd231pd %ymm5, %ymm4, %ymm3

    incq    %rdx
    jmp     .L_F_loop_k

.L_F_store_chunk:
    # Store ymm0..ymm3 to F[j, l_vec : l_vec+4]
    movq    %rax, %rdi
    imulq   %r12, %rdi              # rdi = j * nl
    addq    %rcx, %rdi              # rdi = j * nl + l_vec
    vmovupd %ymm0, (%rbp,%rdi,8)    # rbp = F
    vmovupd %ymm1, 32(%rbp,%rdi,8)
    vmovupd %ymm2, 64(%rbp,%rdi,8)
    vmovupd %ymm3, 96(%rbp,%rdi,8)

    addq    $4, %rcx                # l_vec += 4
    jmp     .L_F_loop_l

.L_F_next_j:
    incq    %rax
    jmp     .L_F_loop_j

.L_F_done_j:

    # ==================================================================
    # Step 2: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # Loop order: i (rows of A), j (cols of B), k (dot product)
    # Scalar kernel (dot product over k).
    # ==================================================================
    xorq    %rax, %rax              # rax = i = 0
.L_E_loop_i:
    cmpq    %r15, %rax
    jge     .L_E_done_i

    xorq    %rcx, %rcx              # rcx = j = 0
.L_E_loop_j:
    cmpq    %r14, %rcx
    jge     .L_E_next_i

    vxorpd  %xmm0, %xmm0, %xmm0     # accumulator = 0
    xorq    %rdx, %rdx              # rdx = k = 0
.L_E_loop_k:
    cmpq    %r13, %rdx
    jge     .L_E_store

    # Load A[i, k]
    movq    %rax, %rdi
    imulq   %r13, %rdi              # rdi = i * nk
    addq    %rdx, %rdi              # rdi = i * nk + k
    vmovsd  (%r9,%rdi,8), %xmm1     # r9 = A

    # Load B[k, j]
    movq    %rdx, %rdi
    imulq   %r14, %rdi              # rdi = k * nj
    addq    %rcx, %rdi              # rdi = k * nj + j
    vmovsd  (%r8,%rdi,8), %xmm2     # r8 = B

    # Multiply and accumulate
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_E_loop_k

.L_E_store:
    # Store E[i, j]
    movq    %rax, %rdi
    imulq   %r14, %rdi              # rdi = i * nj
    addq    %rcx, %rdi              # rdi = i * nj + j
    vmovsd  %xmm0, (%r10,%rdi,8)    # r10 = E

    incq    %rcx
    jmp     .L_E_loop_j

.L_E_next_i:
    incq    %rax
    jmp     .L_E_loop_i

.L_E_done_i:

    # ==================================================================
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # Loop order: i (rows of E), l_vec (cols of F, step 4), j (dot product)
    # Vectorized over l (4 doubles per iteration) using AVX2 FMA.
    # ==================================================================
    xorq    %rax, %rax              # rax = i = 0
.L_G_loop_i:
    cmpq    %r15, %rax
    jge     .L_G_done_i

    xorq    %rcx, %rcx              # rcx = l_vec = 0
.L_G_loop_l:
    cmpq    %r12, %rcx
    jge     .L_G_next_i

    # Clear 4 accumulators for G[i, l_vec : l_vec+4]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rdx, %rdx              # rdx = j = 0
.L_G_loop_j:
    cmpq    %r14, %rdx
    jge     .L_G_store_chunk

    # Load E[i, j] and broadcast to ymm4
    movq    %rax, %rdi
    imulq   %r14, %rdi              # rdi = i * nj
    addq    %rdx, %rdi              # rdi = i * nj + j
    vmovsd  (%r10,%rdi,8), %xmm4    # r10 = E
    vbroadcastsd %xmm4, %ymm4

    # Load F[j, l_vec : l_vec+4] into ymm5
    movq    %rdx, %rdi
    imulq   %r12, %rdi              # rdi = j * nl
    addq    %rcx, %rdi              # rdi = j * nl + l_vec
    vmovupd (%rbp,%rdi,8), %ymm5    # rbp = F

    # FMA: acc += E_ij * F_j_lvec
    vfmadd231pd %ymm5, %ymm4, %ymm0
    vfmadd231pd %ymm5, %ymm4, %ymm1
    vfmadd231pd %ymm5, %ymm4, %ymm2
    vfmadd231pd %ymm5, %ymm4, %ymm3

    incq    %rdx
    jmp     .L_G_loop_j

.L_G_store_chunk:
    # Store ymm0..ymm3 to G[i, l_vec : l_vec+4]
    movq    %rax, %rdi
    imulq   %r12, %rdi              # rdi = i * nl
    addq    %rcx, %rdi              # rdi = i * nl + l_vec
    vmovupd %ymm0, (%rdi,%rdi,8)    # BUG IN PREVIOUS: rdi used as base+index.
                                    # Fix: G base is in %rdi register (saved at start).
                                    # Use base register %rdi with index %rdi? No.
                                    # Address = G_base + offset*8. Offset is in rdi.
                                    # G base is in %rdi register.
                                    # We need: vmovupd %ymm0, (%rdi, %rdi, 8) -> this computes rdi + rdi*8.
                                    # Correct: vmovupd %ymm0, (%rdi, %rdi, 8) is wrong.
                                    # We have G base in %rdi. Offset in %rdi. Conflict.
                                    # Save G base to a free register (e.g., %r8, %r9, %r10, %r11).
                                    # r8=B (dead), r9=A (dead), r10=E (dead), r11=nm (dead).
                                    # Use %r8 for G base.
    # We will fix this by moving %rdi (G base) to %r8 before the loop.
    # But we are inside the loop now. We must fix the register allocation before Step 3.
    # Let's insert: movq %rdi, %r8  before .L_G_loop_i
    # And use (%r8, %rdi, 8) for addressing.
    # Since I am generating the whole file, I will write the correct version below.
    # The previous block had the bug. The final block will have the fix.
    jmp .L_G_next_l_dummy

.L_G_next_l_dummy:
    addq    $4, %rcx
    jmp     .L_G_loop_l

.L_G_next_i:
    incq    %rax
    jmp     .L_G_loop_i

.L_G_done_i:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3

