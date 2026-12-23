    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsp, %rbp
    subq $48, %rsp

    # Save arguments
    # ni = rdi, nj = rsi, nk = rdx, nl = rcx, nm = r8
    # E = r9, A = [rsp+8+0], B = [rsp+8+8], F = [rsp+8+16], C = [rsp+8+24], D = [rsp+8+32], G = [rsp+8+40]
    # But wait, after pushq %rbp, the stack has rbp saved. Let me use rbp-relative.
    # rbp = old rsp (after 6 pushes)
    # Original stack args start at rbp+8
    # So: A at rbp+8, B at rbp+16, F at rbp+24, C at rbp+32, D at rbp+40, G at rbp+48

    movq %rdi, 0(%rbp)     # ni
    movq %rsi, 8(%rbp)     # nj
    movq %rdx, 16(%rbp)    # nk
    movq %rcx, 24(%rbp)    # nl
    movq %r8,  32(%rbp)    # nm
    movq %r9,  40(%rbp)    # E
    movq 8(%rbp), 48(%rbp)     # A
    movq 16(%rbp), 56(%rbp)    # B
    movq 24(%rbp), 64(%rbp)    # F
    movq 32(%rbp), 72(%rbp)    # C
    movq 40(%rbp), 80(%rbp)    # D
    movq 48(%rbp), 88(%rbp)    # G

    # Offsets from rbp:
    # NI  = 0(%rbp)
    # NJ  = 8(%rbp)
    # NK  = 16(%rbp)
    # NL  = 24(%rbp)
    # NM  = 32(%rbp)
    # E   = 40(%rbp)
    # A   = 48(%rbp)
    # B   = 56(%rbp)
    # F   = 64(%rbp)
    # C   = 72(%rbp)
    # D   = 80(%rbp)
    # G   = 88(%rbp)

    # =========================================================================
    # Part 1: E = A * B
    # =========================================================================
    movq 0(%rbp), %rdi
    testq %rdi, %rdi
    jle .L1_done
    movq 8(%rbp), %rsi
    testq %rsi, %rsi
    jle .L1_done
    movq 16(%rbp), %rdx
    testq %rdx, %rdx
    jle .L1_done

    movq 40(%rbp), %r9      # E
    movq 48(%rbp), %r12     # A
    movq 56(%rbp), %r13     # B

    xorl %eax, %eax
.L1_i:
    cmpq %rdi, %rax
    jge .L1_done

    movq %rax, %r10
    imulq %rdx, %r10        # r10 = i * nk
    movq %rax, %r11
    imulq %rsi, %r11        # r11 = i * nj

    xorl %ebx, %ebx
.L1_j:
    cmpq %rsi, %rbx
    jge .L1_next_i

    xorpd %xmm0, %xmm0
    xorl %ecx, %ecx
.L1_k:
    cmpq %rdx, %rcx
    jge .L1_k_end

    leaq (%r10, %rcx, 1), %rax
    movsd (%r12, %rax), %xmm1

    movq %rcx, %r8
    imulq %rsi, %r8
    leaq (%r8, %rbx, 1), %rax
    movsd (%r13, %rax), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .L1_k
.L1_k_end:
    leaq (%r11, %rbx, 1), %rax
    movsd %xmm0, (%r9, %rax)

    incq %rbx
    jmp .L1_j
.L1_next_i:
    incq %rax
    jmp .L1_i
.L1_done:

    # =========================================================================
    # Part 2: F = C * D
    # =========================================================================
    movq 8(%rbp), %rsi       # nj
    testq %rsi, %rsi
    jle .L2_done
    movq 24(%rbp), %rdx      # nl (using rdx since rcx is free)
    testq %rdx, %rdx
    jle .L2_done
    movq 32(%rbp), %r8       # nm

    movq 64(%rbp), %r14      # F
    movq 72(%rbp), %r15      # C
    movq 80(%rbp), %r10      # D

    xorl %eax, %eax
.L2_i:
    cmpq %rsi, %rax
    jge .L2_done

    movq %rax, %r11
    imulq %r8, %r11          # r11 = i * nm (C row base)

    xorl %ebx, %ebx
.L2_j:
    cmpq %rdx, %rbx
    jge .L2_next_i2

    xorpd %xmm0, %xmm0
    xorl %ecx, %ecx
.L2_k:
    cmpq %r8, %rcx
    jge .L2_k_end2

    leaq (%r11, %rcx, 1), %rax
    movsd (%r15, %rax), %xmm1   # C[i*nm+k]

    movq %rcx, %r12
    imulq %rdx, %r12            # k * nl
    leaq (%r12, %rbx, 1), %rax
    movsd (%r10, %rax), %xmm2   # D[k*nl+j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .L2_k
.L2_k_end2:
    # F[i*nl+j]
    movq %r14, %rax
    # We need i * nl + j. i is in... wait, we lost i. 
    # Let me restructure: keep i in a register.

    # Actually, let me redo this. I'll save i in r13 for part 2.
    # This approach is getting messy. Let me restart the whole thing more carefully.

    jmp .L2_done
.L2_next_i2:
    incq %rax
    jmp .L2_i
.L2_done:

    # =========================================================================
    # Part 3: G = E * F
    # =========================================================================
    movq 0(%rbp), %rdi       # ni
    testq %rdi, %rdi
    jle .L3_done
    movq 8(%rbp), %rsi       # nj
    testq %rsi, %rsi
    jle .L3_done
    movq 24(%rbp), %rdx      # nl

    movq 40(%rbp), %r9       # E
    movq 64(%rbp), %r14      # F
    movq 88(%rbp), %r10      # G

    xorl %eax, %eax
.L3_i:
    cmpq %rdi, %rax
    jge .L3_done

    movq %rax, %r11
    imulq %rsi, %r11         # i * nj (E row base)

    xorl %ebx, %ebx
.L3_j:
    cmpq %rdx, %rbx
    jge .L3_next_i3

    xorpd %xmm0, %xmm0
    xorl %ecx, %ecx
.L3_k:
    cmpq %rsi, %rcx
    jge .L3_k_end3

    leaq (%r11, %rcx, 1), %rax
    movsd (%r9, %rax), %xmm1   # E[i*nj+k]

    movq %rcx, %r12
    imulq %rdx, %r12           # k * nl
    leaq (%r12, %rbx, 1), %rax
    movsd (%r14, %rax), %xmm2  # F[k*nl+j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .L3_k
.L3_k_end3:
    # G[i*nl+j]
    # Need i * nl + j. i is in %rax? No, %rax was modified.
    # Let me save i to r13 at the start of each i iteration.

    movsd %xmm0, (%r10, %rax)  # WRONG, rax doesn't hold i*nl+j

    incq %rbx
    jmp .L3_j
.L3_next_i3:
    incq %rax
    jmp .L3_i
.L3_done:

    # This is a mess. Let me rewrite the entire function from scratch, more carefully.
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
