.globl mm3
.text

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args (after 6 pushes): 48+8=56(%rsp)=A, 64=B, 72=F, 80=C, 88=D, 96=G

    # Save base pointers in callee-saved registers
    movq %rdi, %rbp        # rbp = ni
    movq %rsi, %r12        # r12 = nj
    movq %rdx, %r13        # r13 = nk
    movq %rcx, %r14        # r14 = nl
    movq %r8, %r15         # r15 = nm
    movq %r9, %rbx         # rbx = E base
    movq 56(%rsp), %rdi    # rdi = A base
    movq 64(%rsp), %rsi    # rsi = B base
    movq 72(%rsp), %rdx    # rdx = F base
    movq 80(%rsp), %rcx    # rcx = C base
    movq 88(%rsp), %r8     # r8 = D base
    movq 96(%rsp), %r9     # r9 = G base

    # ------------------------------------------------------------------
    # Phase 1: E[i][j] = sum_k A[i][k] * B[k][j]
    # E is rbx, A is rdi, B is rsi
    # rbp=ni, r12=nj, r13=nk
    # ------------------------------------------------------------------
    xorq %r10, %r10        # i counter
.Lp1_i:
    cmpq %rbp, %r10
    jge .Lp1_done

    # Compute A_row = A + i*nk, E_row = E + i*nj
    movq %rdi, %r11        # r11 = A_row
    movq %r10, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %rax, %r11

    movq %rbx, %r9         # r9 = E_row
    movq %r10, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %rax, %r9

    xorq %rcx, %rcx        # j counter
.Lp1_j:
    cmpq %r12, %rcx
    jge .Lp1_next_i

    # Dot product: sum_k A_row[k] * B[k*nj + j]
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rdx, %rdx        # k counter

.Lp1_k_vec:
    # Process 4 elements of k
    movq %r13, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .Lp1_k_tail

    vmovupd (%r11,%rdx,8), %ymm1
    # B[k][j] = B[k*nj + j]
    movq %rdx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    vbroadcastsd (%rsi,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rdx
    jmp .Lp1_k_vec

.Lp1_k_tail:
    cmpq %r13, %rdx
    jge .Lp1_store

    vmovsd (%r11,%rdx,8), %xmm1
    movq %rdx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %rdx
    jmp .Lp1_k_tail

.Lp1_store:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movq %r9, %rax
    vmovsd %xmm0, (%rax,%rcx,8)

    incq %rcx
    jmp .Lp1_j

.Lp1_next_i:
    incq %r10
    jmp .Lp1_i

.Lp1_done:

    # ------------------------------------------------------------------
    # Phase 2: F[i][j] = sum_k C[i][k] * D[k][j]
    # F is rdx (saved earlier), C is rcx (need to reload), D is r8
    # r12=nj, r14=nl, r15=nm
    # ------------------------------------------------------------------
    # Reload C and D from stack
    movq 80(%rsp), %rcx    # C base
    movq 88(%rsp), %r8     # D base
    movq 72(%rsp), %rsi    # F base

    xorq %r10, %r10        # i counter
.Lp2_i:
    cmpq %r12, %r10
    jge .Lp2_done

    # C_row = C + i*nm, F_row = F + i*nl
    movq %rcx, %r11        # r11 = C_row
    movq %r10, %rax
    imulq %r15, %rax
    shlq $3, %rax
    addq %rax, %r11

    movq %rsi, %r9         # r9 = F_row
    movq %r10, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rax, %r9

    xorq %rdi, %rdi        # j counter
.Lp2_j:
    cmpq %r14, %rdi
    jge .Lp2_next_i

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rdx, %rdx        # k counter

.Lp2_k_vec:
    movq %r15, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .Lp2_k_tail

    vmovupd (%r11,%rdx,8), %ymm1
    # D[k][j] = D[k*nl + j]  -- FIXED: use nl not nm
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rdi, %rax
    vbroadcastsd (%r8,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rdx
    jmp .Lp2_k_vec

.Lp2_k_tail:
    cmpq %r15, %rdx
    jge .Lp2_store

    vmovsd (%r11,%rdx,8), %xmm1
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rdi, %rax
    vmovsd (%r8,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %rdx
    jmp .Lp2_k_tail

.Lp2_store:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movq %r9, %rax
    vmovsd %xmm0, (%rax,%rdi,8)

    incq %rdi
    jmp .Lp2_j

.Lp2_next_i:
    incq %r10
    jmp .Lp2_i

.Lp2_done:

    # ------------------------------------------------------------------
    # Phase 3: G[i][j] = sum_k E[i][k] * F[k][j]
    # E is rbx, F is rsi (reload), G is r9 (reload)
    # rbp=ni, r12=nj, r14=nl
    # ------------------------------------------------------------------
    movq 72(%rsp), %rsi    # F base
    movq 96(%rsp), %r9     # G base
    movq %rbx, %rdi        # E base (already in rbx)

    xorq %r10, %r10        # i counter
.Lp3_i:
    cmpq %rbp, %r10
    jge .Lp3_done

    # E_row = E + i*nj, G_row = G + i*nl
    movq %rdi, %r11        # r11 = E_row
    movq %r10, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %rax, %r11

    movq %r9, %r8          # r8 = G_row
    movq %r10, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rax, %r8

    xorq %rcx, %rcx        # j counter
.Lp3_j:
    cmpq %r14, %rcx
    jge .Lp3_next_i

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rdx, %rdx        # k counter

.Lp3_k_vec:
    movq %r12, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .Lp3_k_tail

    vmovupd (%r11,%rdx,8), %ymm1
    # F[k][j] = F[k*nl + j]
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    vbroadcastsd (%rsi,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rdx
    jmp .Lp3_k_vec

.Lp3_k_tail:
    cmpq %r12, %rdx
    jge .Lp3_store

    vmovsd (%r11,%rdx,8), %xmm1
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %rdx
    jmp .Lp3_k_tail

.Lp3_store:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movq %r8, %rax
    vmovsd %xmm0, (%rax,%rcx,8)

    incq %rcx
    jmp .Lp3_j

.Lp3_next_i:
    incq %r10
    jmp .Lp3_i

.Lp3_done:

    # Restore callee-saved registers and return
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
