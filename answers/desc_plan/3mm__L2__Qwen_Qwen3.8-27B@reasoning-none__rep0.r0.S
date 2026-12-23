.text
.globl mm3
.type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8
    pushq %rcx
    pushq %rdx
    pushq %rsi
    pushq %rdi

    # Now:
    # [rsp+8] = rdi = ni
    # [rsp+16] = rsi = nj
    # [rsp+24] = rdx = nk
    # [rsp+32] = rcx = nl
    # [rsp+40] = r8 = nm
    # [rsp+48] = r9 = E
    # [rsp+56] = r10
    # [rsp+64] = r11
    # [rsp+72] = r15
    # [rsp+80] = r14
    # [rsp+88] = r13
    # [rsp+96] = r12
    # [rsp+104] = rbp
    # [rsp+112] = rbx
    # [rsp+120] = A (was [orig_rsp+40])
    # [rsp+128] = B
    # [rsp+136] = F
    # [rsp+144] = C
    # [rsp+152] = D
    # [rsp+160] = G

    movq 8(%rsp), %r11     # ni
    movq 16(%rsp), %r10    # nj
    movq 24(%rsp), %r9     # nk
    movq 32(%rsp), %r8     # nl
    movq 40(%rsp), %r12    # nm
    movq 48(%rsp), %r13    # E
    movq 120(%rsp), %r14   # A
    movq 128(%rsp), %r15   # B
    movq 136(%rsp), %rbp   # F
    movq 144(%rsp), %rbx   # C
    movq 152(%rsp), %rax   # D
    movq 160(%rsp), %rcx   # G

    # Step 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    xorl %esi, %esi        # i = 0
.L1_i:
    cmpq %r11, %rsi
    jge .L1_done
    # Init E[i][j] = 0
    movq %rsi, %rax
    imulq %r10, %rax       # rax = i * nj
    leaq 0(%rax,8), %rax
    leaq 0(%r13,%rax), %rax
    xorl %edx, %edx
.L1_init:
    cmpq %r10, %rdx
    jge .L1_init_done
    movsd $0.0, 0(%rax,%rdx,8)
    addq $1, %rdx
    jmp .L1_init
.L1_init_done:
    xorl %edx, %edx        # p = 0
.L1_p:
    cmpq %r9, %rdx         # nk
    jge .L1_p_done
    # a = A[i][p]
    movq %rsi, %rax
    imulq %r9, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%r14,%rax), %rax
    leaq 0(%rax,%rdx,8), %rax
    movsd 0(%rax), %xmm0
    xorl %ecx, %ecx        # j = 0
.L1_j:
    cmpq %r10, %rcx
    jge .L1_j_done
    # B[p][j]
    movq %rdx, %rax
    imulq %r10, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%r15,%rax), %rax
    leaq 0(%rax,%rcx,8), %rax
    movsd 0(%rax), %xmm1
    mulsd %xmm0, %xmm1
    # E[i][j]
    movq %rsi, %rax
    imulq %r10, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%r13,%rax), %rax
    leaq 0(%rax,%rcx,8), %rax
    movsd 0(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 0(%rax)
    addq $1, %rcx
    jmp .L1_j
.L1_j_done:
    addq $1, %rdx
    jmp .L1_p
.L1_p_done:
    addq $1, %rsi
    jmp .L1_i
.L1_done:
    # Step 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    xorl %esi, %esi        # i = 0
.L2_i:
    cmpq %r10, %rsi
    jge .L2_done
    # Init F[i][j] = 0
    movq %rsi, %rax
    imulq %r8, %rax        # i * nl
    leaq 0(%rax,8), %rax
    leaq 0(%rbp,%rax), %rax
    xorl %edx, %edx
.L2_init:
    cmpq %r8, %rdx
    jge .L2_init_done
    movsd $0.0, 0(%rax,%rdx,8)
    addq $1, %rdx
    jmp .L2_init
.L2_init_done:
    xorl %edx, %edx        # p = 0
.L2_p:
    cmpq %r12, %rdx        # nm
    jge .L2_p_done
    # a = C[i][p]
    movq %rsi, %rax
    imulq %r12, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%rbx,%rax), %rax
    leaq 0(%rax,%rdx,8), %rax
    movsd 0(%rax), %xmm0
    xorl %ecx, %ecx        # j = 0
.L2_j:
    cmpq %r8, %rcx
    jge .L2_j_done
    # D[p][j]
    movq %rdx, %rax
    imulq %r8, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%rax,%rax,0), %rax  # wrong
    leaq 0(%rax,%rax,0), %rax
    # D is in rax originally, but we overwrote it. Let me reload.
    movq 152(%rsp), %rax   # D
    movq %rdx, %rbx        # p
    imulq %r8, %rbx        # rbx = p * nl
    leaq 0(%rbx,8), %rbx
    leaq 0(%rax,%rbx), %rbx
    leaq 0(%rbx,%rcx,8), %rbx
    movsd 0(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    # F[i][j]
    movq %rsi, %rax
    imulq %r8, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%rbp,%rax), %rax
    leaq 0(%rax,%rcx,8), %rax
    movsd 0(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 0(%rax)
    addq $1, %rcx
    jmp .L2_j
.L2_j_done:
    addq $1, %rdx
    jmp .L2_p
.L2_p_done:
    addq $1, %rsi
    jmp .L2_i
.L2_done:
    # Step 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    xorl %esi, %esi        # i = 0
.L3_i:
    cmpq %r11, %rsi
    jge .L3_done
    # Init G[i][j] = 0
    movq %rsi, %rax
    imulq %r8, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%rcx,%rax), %rax
    xorl %edx, %edx
.L3_init:
    cmpq %r8, %rdx
    jge .L3_init_done
    movsd $0.0, 0(%rax,%rdx,8)
    addq $1, %rdx
    jmp .L3_init
.L3_init_done:
    xorl %edx, %edx        # p = 0
.L3_p:
    cmpq %r10, %rdx        # nj
    jge .L3_p_done
    # a = E[i][p]
    movq %rsi, %rax
    imulq %r10, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%r13,%rax), %rax
    leaq 0(%rax,%rdx,8), %rax
    movsd 0(%rax), %xmm0
    xorl %ecx, %ecx        # j = 0
.L3_j:
    cmpq %r8, %rcx
    jge .L3_j_done
    # F[p][j]
    movq %rdx, %rax
    imulq %r8, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%rbp,%rax), %rax
    leaq 0(%rax,%rcx,8), %rax
    movsd 0(%rax), %xmm1
    mulsd %xmm0, %xmm1
    # G[i][j]
    movq %rsi, %rax
    imulq %r8, %rax
    leaq 0(%rax,8), %rax
    leaq 0(%rcx,%rax), %rax
    leaq 0(%rax,%rcx,8), %rax
    movsd 0(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 0(%rax)
    addq $1, %rcx
    jmp .L3_j
.L3_j_done:
    addq $1, %rdx
    jmp .L3_p
.L3_p_done:
    addq $1, %rsi
    jmp .L3_i
.L3_done:
    # Epilogue
    popq %rdi
    popq %rsi
    popq %rdx
    popq %rcx
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
