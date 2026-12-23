.globl mm3
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack to 16-byte boundary

    # Save dimensions in callee-saved registers
    movq %rdi, %rbx            # ni
    movq %rsi, %rbp            # nj
    movq %rdx, %r12            # nk
    movq %rcx, %r13            # nl
    movq %r8,  %r14            # nm

    # Load matrix pointers from stack (after 56 bytes of stack adjustment)
    movq 64(%rsp), %r15        # A
    movq 72(%rsp), %r10        # B
    movq 80(%rsp), %r11        # F (scratch)
    movq 88(%rsp), %r8         # C
    movq 96(%rsp), %r9         # D
    movq 104(%rsp), %rdx       # G

    # E is in original r9, save it
    movq %r9, %rcx             # E

    # ============ Compute E = A * B ============
    xorq %rsi, %rsi            # i = 0
.L_outer_i_AB:
    cmpq %rbx, %rsi
    jge .L_end_i_AB
    
    # rowA = A + i*nk*8
    movq %rsi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r15,%rax), %rdi     # rdi = &A[i][0]

    # rowE = E + i*nj*8
    movq %rsi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%rcx,%rax), %r9      # r9 = &E[i][0]

    # Vectorized over j (4 at a time)
    xorl %r14d, %r14d          # j = 0 (using r14d as we need the full r14 for nm later)
    cmpq $4, %rbp
    jl .L_scalar_AB_tail

.L_vector_AB_loop:
    leaq 3(%r14), %rax
    cmpq %rbp, %rax
    jge .L_scalar_AB_tail
    
    vxorpd %ymm0, %ymm0, %ymm0 # accumulator
    
    xorl %r12d, %r12d          # k = 0 (but need r12 for nk, use ecx instead)
    xorl %ecx, %ecx            # k = 0
    
.L_inner_k_AB:
    # load A[i][k] and broadcast
    movsd (%rdi,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    # B[k][j] = B + k*nj*8 + j*8
    movq %rcx, %rax
    imulq %rbp, %rax           # k*nj
    shlq $3, %rax
    leaq (%r10,%rax), %rsi
    leaq (%rsi,%r14,8), %rsi
    vmovupd (%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    incq %rcx
    cmpq %r12, %rcx
    jl .L_inner_k_AB
    
    # Store to E[i][j..j+3]
    leaq (%r9,%r14,8), %rax
    vmovupd %ymm0, (%rax)
    addq $4, %r14
    jmp .L_vector_AB_loop

.L_scalar_AB_tail:
    cmpq %rbp, %r14
    jge .L_next_i_AB
.L_scalar_AB_inner:
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx            # k = 0
.L_scalar_AB_k:
    movsd (%rdi,%rcx,8), %xmm1
    movq %rcx, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%r10,%rax), %rsi
    movsd (%rsi,%r14,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r12, %rcx
    jl .L_scalar_AB_k
    movsd %xmm0, (%r9,%r14,8)
    incq %r14
    cmpq %rbp, %r14
    jl .L_scalar_AB_inner

.L_next_i_AB:
    incq %rsi
    jmp .L_outer_i_AB
.L_end_i_AB:

    # ============ Compute F = C * D ============
    # r8 = C, r9 = D, r11 = F, r14 = nm (saved), r13 = nl, rbp = nj
    xorq %rsi, %rsi            # j2 = 0
.L_outer_j_CD:
    cmpq %rbp, %rsi
    jge .L_end_j_CD
    
    # rowC = C + j2*nm*8
    movq %rsi, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rdi      # rdi = &C[j2][0]

    # rowF = F + j2*nl*8
    movq %rsi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r11,%rax), %r10     # r10 = &F[j2][0]

    # Vectorized over l (4 at a time)
    xorl %r12d, %r12d          # l = 0
    cmpq $4, %r13
    jl .L_scalar_CD_tail

.L_vector_CD_loop:
    leaq 3(%r12), %rax
    cmpq %r13, %rax
    jge .L_scalar_CD_tail
    
    vxorpd %ymm0, %ymm0, %ymm0
    
    xorl %ecx, %ecx            # m = 0
.L_inner_m_CD:
    movsd (%rdi,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    movq %rcx, %rax
    imulq %r13, %rax           # m*nl
    shlq $3, %rax
    leaq (%r9,%rax), %rsi      # &D[m][0]
    leaq (%rsi,%r12,8), %rsi
    vmovupd (%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    incq %rcx
    cmpq %r14, %rcx
    jl .L_inner_m_CD
    
    leaq (%r10,%r12,8), %rax
    vmovupd %ymm0, (%rax)
    addq $4, %r12
    jmp .L_vector_CD_loop

.L_scalar_CD_tail:
    cmpq %r13, %r12
    jge .L_next_j_CD
.L_scalar_CD_inner:
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx            # m = 0
.L_scalar_CD_m:
    movsd (%rdi,%rcx,8), %xmm1
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %rsi
    movsd (%rsi,%r12,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r14, %rcx
    jl .L_scalar_CD_m
    movsd %xmm0, (%r10,%r12,8)
    incq %r12
    cmpq %r13, %r12
    jl .L_scalar_CD_inner

.L_next_j_CD:
    incq %rsi
    jmp .L_outer_j_CD
.L_end_j_CD:

    # ============ Compute G = E * F ============
    # rcx = E (saved), r11 = F (saved), rdx = G (saved)
    # rbp = nj, r13 = nl, rbx = ni
    xorq %rsi, %rsi            # i = 0
.L_outer_i_EF:
    cmpq %rbx, %rsi
    jge .L_end_i_EF
    
    # rowE = E + i*nj*8
    movq %rsi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%rcx,%rax), %rdi     # rdi = &E[i][0]

    # rowG = G + i*nl*8
    movq %rsi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rdx,%rax), %r9      # r9 = &G[i][0]

    # Vectorized over l (4 at a time)
    xorl %r12d, %r12d          # l = 0
    cmpq $4, %r13
    jl .L_scalar_EF_tail

.L_vector_EF_loop:
    leaq 3(%r12), %rax
    cmpq %r13, %rax
    jge .L_scalar_EF_tail
    
    vxorpd %ymm0, %ymm0, %ymm0
    
    xorl %ecx, %ecx            # j = 0
.L_inner_j_EF:
    movsd (%rdi,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    movq %rcx, %rax
    imulq %r13, %rax           # j*nl
    shlq $3, %rax
    leaq (%r11,%rax), %rsi     # &F[j][0]
    leaq (%rsi,%r12,8), %rsi
    vmovupd (%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    incq %rcx
    cmpq %rbp, %rcx
    jl .L_inner_j_EF
    
    leaq (%r9,%r12,8), %rax
    vmovupd %ymm0, (%rax)
    addq $4, %r12
    jmp .L_vector_EF_loop

.L_scalar_EF_tail:
    cmpq %r13, %r12
    jge .L_next_i_EF
.L_scalar_EF_inner:
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx            # j = 0
.L_scalar_EF_j:
    movsd (%rdi,%rcx,8), %xmm1
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r11,%rax), %rsi
    movsd (%rsi,%r12,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %rbp, %rcx
    jl .L_scalar_EF_j
    movsd %xmm0, (%r9,%r12,8)
    incq %r12
    cmpq %r13, %r12
    jl .L_scalar_EF_inner

.L_next_i_EF:
    incq %rsi
    jmp .L_outer_i_EF
.L_end_i_EF:

    # Epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
