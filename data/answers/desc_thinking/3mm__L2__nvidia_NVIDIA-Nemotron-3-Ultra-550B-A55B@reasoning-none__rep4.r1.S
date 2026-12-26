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
    # %r9  = E,      56(%rsp) = A, 64(%rsp) = B,
    # 72(%rsp) = F,  80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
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

    # Initialize accumulators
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
    movq %rax, %rbp
    imulq %r13, %rbp
    leaq (%r10,%rbp,8), %rbp # %rbp = &A[i * nk]

    xorq %rdx, %rdx          # k = 0
.loop_k_E:
    cmpq %r13, %rdx
    jge .end_loop_k_E

    # Load 4 elements from A (i, k..k+3) -> broadcast to ymm regs
    vmovupd (%rbp,%rdx,8), %ymm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd 8(%rbp,%rdx,8), %ymm2
    vbroadcastsd %xmm2, %ymm2
    vmovupd 16(%rbp,%rdx,8), %ymm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd 24(%rbp,%rdx,8), %ymm4
    vbroadcastsd %xmm4, %ymm4

    # Load 4 rows of B (k+0..k+3, j..j+3) -> 4 ymm regs
    # B_row = &B[(k+offset)*nj + j]
    movq %rdx, %rsi
    imulq %r12, %rsi
    addq %rbx, %rsi
    salq $3, %rsi            # %rsi = &B[(k+0)*nj + j]
    addq %r8, %rsi
    vmovupd (%rsi), %ymm5

    leaq (%r8,%r12,8), %rsi  # %rsi = &B[(k+1)*nj + j] (stride nj*8)
    # Actually need to add stride to previous address.
    # Previous rsi = B + (k*nj + j)*8. Next = B + ((k+1)*nj + j)*8 = prev + nj*8.
    leaq (%rsi,%r12,8), %rsi # This is wrong logic. Let's use base + index.
    # Better: compute base address for k+1
    movq %rdx, %rsi
    incq %rsi
    imulq %r12, %rsi
    addq %rbx, %rsi
    salq $3, %rsi
    addq %r8, %rsi
    vmovupd (%rsi), %ymm6

    movq %rdx, %rsi
    addq $2, %rsi
    imulq %r12, %rsi
    addq %rbx, %rsi
    salq $3, %rsi
    addq %r8, %rsi
    vmovupd (%rsi), %ymm7

    movq %rdx, %rsi
    addq $3, %rsi
    imulq %r12, %rsi
    addq %rbx, %rsi
    salq $3, %rsi
    addq %r8, %rsi
    vmovupd (%rsi), %ymm8

    # FMAs
    vfmadd231pd %ymm5, %ymm1, %ymm0
    vfmadd231pd %ymm6, %ymm2, %ymm0
    vfmadd231pd %ymm7, %ymm3, %ymm0
    vfmadd231pd %ymm8, %ymm4, %ymm0

    addq $4, %rdx
    jmp .loop_k_E

.end_loop_k_E:
    # Horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Store to E[i * nj + j]
    movq %rax, %rsi
    imulq %r12, %rsi
    addq %rbx, %rsi
    vmovsd %xmm0, (%r9,%rsi,8)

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

    # rsi = C base (saved in %rsi), rdx = D base (saved in %rdx)
    # C[j * nm + m], D[m * nl + l]
    movq %rax, %rbp
    imulq %r15, %rbp
    leaq (%rsi,%rbp,8), %rbp # %rbp = &C[j * nm]

    xorq %rcx, %rcx          # m = 0
.loop_m_F:
    cmpq %r15, %rcx
    jge .end_loop_m_F

    vmovupd (%rbp,%rcx,8), %ymm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd 8(%rbp,%rcx,8), %ymm2
    vbroadcastsd %xmm2, %ymm2
    vmovupd 16(%rbp,%rcx,8), %ymm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd 24(%rbp,%rcx,8), %ymm4
    vbroadcastsd %xmm4, %ymm4

    # Load D rows: D[m * nl + l]
    movq %rcx, %rsi
    imulq %r14, %rsi
    addq %rbx, %rsi
    salq $3, %rsi
    addq %rdx, %rsi          # %rsi = &D[m * nl + l]
    vmovupd (%rsi), %ymm5

    leaq (%rdx,%r14,8), %rsi # Next row m+1: &D[(m+1)*nl + l] = &D[m*nl + l] + nl*8
    # Actually %rsi currently holds &D[m*nl + l]. Next is %rsi + %r14*8.
    leaq (%rsi,%r14,8), %rsi
    vmovupd (%rsi), %ymm6

    leaq (%rsi,%r14,8), %rsi
    vmovupd (%rsi), %ymm7

    leaq (%rsi,%r14,8), %rsi
    vmovupd (%rsi), %ymm8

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
    movq %rax, %rsi
    imulq %r14, %rsi
    addq %rbx, %rsi
    vmovsd %xmm0, (%rdi,%rsi,8)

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

    xorq %rdx, %rdx          # j = 0
.loop_j_G:
    cmpq %r12, %rdx
    jge .end_loop_j_G

    vmovupd (%rbp,%rdx,8), %ymm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd 8(%rbp,%rdx,8), %ymm2
    vbroadcastsd %xmm2, %ymm2
    vmovupd 16(%rbp,%rdx,8), %ymm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd 24(%rbp,%rdx,8), %ymm4
    vbroadcastsd %xmm4, %ymm4

    # Load F rows: F[j * nl + l]
    movq %rdx, %rsi
    imulq %r14, %rsi
    addq %rbx, %rsi
    salq $3, %rsi
    addq %rdi, %rsi          # %rsi = &F[j * nl + l]
    vmovupd (%rsi), %ymm5

    leaq (%rsi,%r14,8), %rsi # Next row j+1
    vmovupd (%rsi), %ymm6

    leaq (%rsi,%r14,8), %rsi
    vmovupd (%rsi), %ymm7

    leaq (%rsi,%r14,8), %rsi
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
    movq %rax, %rsi
    imulq %r14, %rsi
    addq %rbx, %rsi
    vmovsd %xmm0, (%rcx,%rsi,8)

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
