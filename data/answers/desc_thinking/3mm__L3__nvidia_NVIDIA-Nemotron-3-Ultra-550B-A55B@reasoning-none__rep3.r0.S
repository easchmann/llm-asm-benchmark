.text
.globl mm3
.type mm3,@function
mm3:
    # mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # stack: [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15    # ni
    movq %rsi, %r14    # nj
    movq %rdx, %r13    # nk
    movq %rcx, %r12    # nl
    movq %r8, %r11     # nm
    movq %r9, %r10     # E (ni*nj)

    movq 8(%rbp), %r9  # A (ni*nk)
    movq 16(%rbp), %r8 # B (nk*nj)
    movq 24(%rbp), %rcx# F (nj*nl)
    movq 32(%rbp), %rdx# C (nj*nm)
    movq 40(%rbp), %rsi# D (nm*nl)
    movq 48(%rbp), %rdi# G (ni*nl)

    # =============================================
    # Step 1: E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # =============================================
    testq %r15, %r15
    jz .L_end_step1
    movq %r15, %rbp   # ni
.L_outer_i_ab:
    testq %r14, %r14
    jz .L_next_i_ab
    movq %r14, %rbx   # nj
.L_outer_j_ab:
    # Compute E[i*nj + j]
    vxorpd %ymm0, %ymm0, %ymm0
    testq %r13, %r13
    jz .L_store_e
    movq %r13, %rcx   # nk
    movq %r9, %rsi    # A
    movq %r8, %rdi    # B
    movq %rbp, %rax
    imulq %r13, %rax  # i * nk
    leaq (%rsi,%rax,8), %rsi  # A + i*nk
    movq %rbx, %rax
    imulq %r14, %rax  # j
    leaq (%rdi,%rax,8), %rdi  # B + j  (Will adjust inside loop for k*nj)
    # Actually B is k*nj + j. Better to compute base B + j, then stride nj.
    movq %r8, %rdi
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rax, %rdi   # B + j
.L_k_loop_ab:
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq %r14, %rdi   # stride nj * 8
    decq %rcx
    jnz .L_k_loop_ab
.L_store_e:
    movq %rbp, %rax
    decq %rax
    imulq %r14, %rax
    addq %rbx, %rax
    decq %rax
    leaq (%r10,%rax,8), %rdi
    movsd %xmm0, (%rdi)
    decq %rbx
    jnz .L_outer_j_ab
.L_next_i_ab:
    decq %rbp
    jnz .L_outer_i_ab

.L_end_step1:
    # =============================================
    # Step 2: F = C * D  (nj x nm) * (nm x nl) -> (nj x nl)
    # =============================================
    testq %r14, %r14
    jz .L_end_step2
    movq %r14, %rbp   # nj
.L_outer_i_cd:
    testq %r12, %r12
    jz .L_next_i_cd
    movq %r12, %rbx   # nl
.L_outer_j_cd:
    vxorpd %ymm0, %ymm0, %ymm0
    testq %r11, %r11
    jz .L_store_f
    movq %r11, %rcx   # nm
    movq %rdx, %rsi   # C
    movq %rsi, %rdi   # D (overwrites rsi, save C base)
    # Actually need C and D bases. rdx=C, rsi=D.
    movq %rdx, %rsi
    movq 32(%rbp), %rdi # Reload D from stack? No, rsi was D. Let's use saved regs.
    # Registers: r15=ni, r14=nj, r13=nk, r12=nl, r11=nm, r10=E
    # r9=A, r8=B, rcx=F, rdx=C, rsi=D, rdi=G
    # rbp, rbx used for loops.
    movq %rdx, %rsi   # C
    movq 40(%rbp), %rdi # D (from stack frame)
    movq %rbp, %rax
    imulq %r11, %rax  # i * nm
    leaq (%rsi,%rax,8), %rsi  # C + i*nm
    movq %rbx, %rax
    imulq %r12, %rax  # j
    leaq (%rdi,%rax,8), %rdi  # D + j  (Wait, D is nm x nl. Element k*nl + j. So base D + j, stride nl)
    # Correct: D[k*nl + j]. Base D + j*8. Stride nl*8.
    movq 40(%rbp), %rdi
    movq %rbx, %rax
    addq %rax, %rdi   # D + j
.L_k_loop_cd:
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq %r12, %rdi   # stride nl * 8
    decq %rcx
    jnz .L_k_loop_cd
.L_store_f:
    movq %rbp, %rax
    decq %rax
    imulq %r12, %rax
    addq %rbx, %rax
    decq %rax
    leaq (%rcx,%rax,8), %rdi # rcx is F pointer (argument 4, saved in rcx initially, but clobbered)
    # F pointer is at 24(%rbp)
    movq 24(%rbp), %rdi
    leaq (%rdi,%rax,8), %rdi
    movsd %xmm0, (%rdi)
    decq %rbx
    jnz .L_outer_j_cd
.L_next_i_cd:
    decq %rbp
    jnz .L_outer_i_cd

.L_end_step2:
    # =============================================
    # Step 3: G = E * F  (ni x nj) * (nj x nl) -> (ni x nl)
    # =============================================
    testq %r15, %r15
    jz .L_done
    movq %r15, %rbp   # ni
.L_outer_i_ef:
    testq %r12, %r12
    jz .L_next_i_ef
    movq %r12, %rbx   # nl
.L_outer_j_ef:
    vxorpd %ymm0, %ymm0, %ymm0
    testq %r14, %r14
    jz .L_store_g
    movq %r14, %rcx   # nj
    movq %r10, %rsi   # E
    movq 24(%rbp), %rdi # F
    movq %rbp, %rax
    imulq %r14, %rax  # i * nj
    leaq (%rsi,%rax,8), %rsi  # E + i*nj
    movq %rbx, %rax
    imulq %r12, %rax  # j
    leaq (%rdi,%rax,8), %rdi  # F + j  (F is nj x nl. k*nl + j. Base F+j, stride nl)
    movq 24(%rbp), %rdi
    movq %rbx, %rax
    addq %rax, %rdi   # F + j
.L_k_loop_ef:
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq %r12, %rdi   # stride nl * 8
    decq %rcx
    jnz .L_k_loop_ef
.L_store_g:
    movq %rbp, %rax
    decq %rax
    imulq %r12, %rax
    addq %rbx, %rax
    decq %rax
    leaq (%rdi,%rax,8), %rdi # rdi is G (argument 6, in rdi initially, but clobbered)
    # G pointer is at 48(%rbp)
    movq 48(%rbp), %rdi
    leaq (%rdi,%rax,8), %rdi
    movsd %xmm0, (%rdi)
    decq %rbx
    jnz .L_outer_j_ef
.L_next_i_ef:
    decq %rbp
    jnz .L_outer_i_ef

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
