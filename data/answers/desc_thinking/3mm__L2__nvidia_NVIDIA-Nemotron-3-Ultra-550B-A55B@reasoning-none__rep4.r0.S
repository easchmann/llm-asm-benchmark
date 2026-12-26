.section .text
.globl mm3
.type mm3, @function
mm3:
    # --- Prologue ---
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # --- Register Assignment ---
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
    # %r9  = E,      (%rsp+56) = A, (%rsp+64) = B,
    # (%rsp+72) = F, (%rsp+80) = C, (%rsp+88) = D, (%rsp+96) = G
    movq %rdi, %r11      # %r11 = ni
    movq %rsi, %r12      # %r12 = nj
    movq %rdx, %r13      # %r13 = nk
    movq %rcx, %r14      # %r14 = nl
    movq %r8, %r15       # %r15 = nm
    movq %r9, %r9        # %r9  = E
    movq 56(%rsp), %r10  # %r10 = A
    movq 64(%rsp), %r8   # %r8  = B
    movq 72(%rsp), %rdi  # %rdi = F
    movq 80(%rsp), %rsi  # %rsi = C
    movq 88(%rsp), %rdx  # %rdx = D
    movq 96(%rsp), %rcx  # %rcx = G

    # ========================================================================
    # Step 1: Compute E = A * B  (ni x nj)
    # A: ni x nk (%r10), B: nk x nj (%r8), E: ni x nj (%r9)
    # ========================================================================
    xorq %rax, %rax          # i = 0
.loop_i_E:
    cmpq %r11, %rax
    jge .end_loop_i_E

    xorq %rbx, %rbx          # j = 0
.loop_j_E:
    cmpq %r12, %rbx
    jge .end_loop_j_E

    # Initialize accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11
    vxorpd %ymm12, %ymm12, %ymm12
    vxorpd %ymm13, %ymm13, %ymm13
    vxorpd %ymm14, %ymm14, %ymm14
    vxorpd %ymm15, %ymm15, %ymm15

    # r10 = A base, r8 = B base
    # A[i * nk + k], B[k * nj + j]
    movq %rax, %rdi          # rdi = i
    imulq %r13, %rdi         # rdi = i * nk
    leaq (%r10,%rdi,8), %rdi # rdi = &A[i* nk]

    movq %rbx, %rsi          # rsi = j
    # rsi = j, we need &B[k*nj + j] inside k loop

    xorq %rbp, %rbp          # k = 0
.loop_k_E:
    cmpq %r13, %rbp
    jge .end_loop_k_E

    # Load 4 elements from A (i, k..k+3) -> broadcast to 4 ymm regs
    # We unroll k by 4
    vmovupd (%rdi,%rbp,8), %ymm1       # Load 4 doubles from A
    vbroadcastsd %xmm1, %ymm1          # Broadcast A[i, k+0] to ymm1
    vbroadcastsd 8(%rdi,%rbp,8), %ymm2 # Broadcast A[i, k+1] to ymm2
    vbroadcastsd 16(%rdi,%rbp,8), %ymm3 # Broadcast A[i, k+2] to ymm3
    vbroadcastsd 24(%rdi,%rbp,8), %ymm4 # Broadcast A[i, k+3] to ymm4

    # Load 4 rows of B (k+0..k+3, j..j+3) -> 4 ymm regs
    # B_row0 = &B[(k+0)*nj + j]
    movq %rbp, %rdx
    imulq %r12, %rdx
    leaq (%r8,%rdx,8), %rdx
    addq %rbx, %rdx
    salq $3, %rdx            # %rdx = &B[(k+0)*nj + j]
    vmovupd (%rdx), %ymm5    # Load B[k+0, j..j+3]

    leaq %r12(%rdx), %rdx    # %rdx = &B[(k+1)*nj + j] (since stride is nj*8)
    vmovupd (%rdx), %ymm6    # Load B[k+1, j..j+3]

    leaq %r12(%rdx), %rdx    # %rdx = &B[(k+2)*nj + j]
    vmovupd (%rdx), %ymm7    # Load B[k+2, j..j+3]

    leaq %r12(%rdx), %rdx    # %rdx = &B[(k+3)*nj + j]
    vmovupd (%rdx), %ymm8    # Load B[k+3, j..j+3]

    # FMAs
    vfmadd231pd %ymm5, %ymm1, %ymm0
    vfmadd231pd %ymm6, %ymm2, %ymm0
    vfmadd231pd %ymm7, %ymm3, %ymm0
    vfmadd231pd %ymm8, %ymm4, %ymm0

    addq $4, %rbp
    jmp .loop_k_E

.end_loop_k_E:
    # Horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax,8,%rbx,8) # E[i*nj + j] = sum. Wait, addressing.
    # E is ni x nj. Index = i * nj + j.
    # r9 = E base. rax = i. rbx = j.
    leaq (%r9,%rax,8), %rdx
    leaq (%rdx,%rbx,8), %rdx
    # Actually, scale index: i * nj + j.
    # We can compute index in rdx.
    movq %rax, %rdx
    imulq %r12, %rdx
    addq %rbx, %rdx
    vmovsd %xmm0, (%r9,%rdx,8)

    incq %rbx
    jmp .loop_j_E

.end_loop_j_E:
    incq %rax
    jmp .loop_i_E

.end_loop_E:

    # ========================================================================
    # Step 2: Compute F = C * D  (nj x nl)
    # C: nj x nm (%rsi), D: nm x nl (%rdx), F: nj x nl (%rdi)
    # ========================================================================
    xorq %rax, %rax          # j = 0
.loop_j_F:
    cmpq %r12, %rax
    jge .end_loop_j_F

    xorq %rbx, %rbx          # l = 0
.loop_l_F:
    cmpq %r14, %rbx
    jge .end_loop_l_F

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11
    vxorpd %ymm12, %ymm12, %ymm12
    vxorpd %ymm13, %ymm13, %ymm13
    vxorpd %ymm14, %ymm14, %ymm14
    vxorpd %ymm15, %ymm15, %ymm15

    # rsi = C base, rdx = D base
    # C[j * nm + m], D[m * nl + l]
    movq %rax, %rbp
    imulq %r15, %rbp
    leaq (%rsi,%rbp,8), %rbp # %rbp = &C[j * nm]

    movq %rbx, %r8           # r8 = l

    xorq %rcx, %rcx          # m = 0
.loop_m_F:
    cmpq %r15, %rcx
    jge .end_loop_m_F

    vmovupd (%rbp,%rcx,8), %ymm1
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd 8(%rbp,%rcx,8), %ymm2
    vbroadcastsd 16(%rbp,%rcx,8), %ymm3
    vbroadcastsd 24(%rbp,%rcx,8), %ymm4

    # Load D rows
    movq %rcx, %rdx
    imulq %r14, %rdx
    leaq (%rdx,%r8,8), %rdx
    # Wait, D is nm x nl. Row m is at D + m * nl.
    # Element (m, l) is at D + m*nl + l.
    # We want 4 elements from row m: l, l+1, l+2, l+3
    # But we are iterating m. So for fixed l, we load D[m, l..l+3].
    # Address = D + (m * nl + l) * 8
    movq %rcx, %rdx
    imulq %r14, %rdx
    addq %r8, %rdx
    salq $3, %rdx
    addq 88(%rsp), %rdx      # 88(%rsp) is D base
    vmovupd (%rdx), %ymm5

    leaq %r14(%rdx), %rdx    # Next row m+1
    vmovupd (%rdx), %ymm6

    leaq %r14(%rdx), %rdx    # Next row m+2
    vmovupd (%rdx), %ymm7

    leaq %r14(%rdx), %rdx    # Next row m+3
    vmovupd (%rdx), %ymm8

    vfmadd231pd %ymm5, %ymm1, %ymm0
    vfmadd231pd %ymm6, %ymm2, %ymm0
    vfmadd231pd %ymm7, %ymm3, %ymm0
    vfmadd231pd %ymm8, %ymm4, %ymm0

    addq $4, %rcx
    jmp .loop_m_F

.end_loop_m_F:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Store to F[j * nl + l]
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rbx, %rdx
    vmovsd %xmm0, (%rdi,%rdx,8)

    incq %rbx
    jmp .loop_l_F

.end_loop_l_F:
    incq %rax
    jmp .loop_j_F

.end_loop_F:

    # ========================================================================
    # Step 3: Compute G = E * F  (ni x nl)
    # E: ni x nj (%r9), F: nj x nl (%rdi), G: ni x nl (%rcx)
    # ========================================================================
    xorq %rax, %rax          # i = 0
.loop_i_G:
    cmpq %r11, %rax
    jge .end_loop_i_G

    xorq %rbx, %rbx          # l = 0
.loop_l_G:
    cmpq %r14, %rbx
    jge .end_loop_l_G

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11
    vxorpd %ymm12, %ymm12, %ymm12
    vxorpd %ymm13, %ymm13, %ymm13
    vxorpd %ymm14, %ymm14, %ymm14
    vxorpd %ymm15, %ymm15, %ymm15

    # E[i * nj + j], F[j * nl + l]
    movq %rax, %rbp
    imulq %r12, %rbp
    leaq (%r9,%rbp,8), %rbp  # %rbp = &E[i * nj]

    movq %rbx, %r8           # r8 = l

    xorq %rdx, %rdx          # j = 0
.loop_j_G:
    cmpq %r12, %rdx
    jge .end_loop_j_G

    vmovupd (%rbp,%rdx,8), %ymm1
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd 8(%rbp,%rdx,8), %ymm2
    vbroadcastsd 16(%rbp,%rdx,8), %ymm3
    vbroadcastsd 24(%rbp,%rdx,8), %ymm4

    # Load F rows
    movq %rdx, %rsi
    imulq %r14, %rsi
    addq %r8, %rsi
    salq $3, %rsi
    addq %rdi, %rsi          # %rsi = &F[j * nl + l]
    vmovupd (%rsi), %ymm5

    leaq %r14(%rsi), %rsi
    vmovupd (%rsi), %ymm6

    leaq %r14(%rsi), %rsi
    vmovupd (%rsi), %ymm7

    leaq %r14(%rsi), %rsi
    vmovupd (%rsi), %ymm8

    vfmadd231pd %ymm5, %ymm1, %ymm0
    vfmadd231pd %ymm6, %ymm2, %ymm0
    vfmadd231pd %ymm7, %ymm3, %ymm0
    vfmadd231pd %ymm8, %ymm4, %ymm0

    addq $4, %rdx
    jmp .loop_j_G

.end_loop_j_G:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Store to G[i * nl + l]
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rbx, %rdx
    vmovsd %xmm0, (%rcx,%rdx,8)

    incq %rbx
    jmp .loop_l_G

.end_loop_l_G:
    incq %rax
    jmp .loop_i_G

.end_loop_G:

    # --- Epilogue ---
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
