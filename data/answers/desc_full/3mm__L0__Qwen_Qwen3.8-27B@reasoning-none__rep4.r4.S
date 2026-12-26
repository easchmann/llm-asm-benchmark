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
    subq $64, %rsp

    # Save arguments
    # System V: rdi, rsi, rdx, rcx, r8, r9, then stack: 1, 2, 3, 4, 5
    # ni = rdi, nj = rsi, nk = rdx, nl = rcx, nm = r8
    # E = r9, A = [rsp+8+0], B = [rsp+8+8], F = [rsp+8+16], C = [rsp+8+24], D = [rsp+8+32], G = [rsp+8+40]
    # After push rbp, original rsp is rbp. Stack args are at rbp+8, rbp+16, etc.
    # But we also pushed 5 more regs, so original rsp = rbp - 5*8 = rbp - 40? No.
    # Let me be careful:
    # Entry: rsp points to first stack arg
    # push rbp: rsp -= 8, rbp points to saved rbp
    # push rbx: rsp -= 8
    # push r12: rsp -= 8
    # push r13: rsp -= 8
    # push r14: rsp -= 8
    # push r15: rsp -= 8
    # Now rbp = original rsp (the saved rbp was pushed first, so rbp holds the value of rsp at entry)
    # Stack args are at: rbp+8 (A), rbp+16 (B), rbp+24 (F), rbp+32 (C), rbp+40 (D), rbp+48 (G)
    # Current rsp is 6*8 = 48 bytes below rbp.

    # Save ni, nj, nk, nl, nm, E, A, B, F, C, D, G to local variables
    # Offset from rbp:
    # ni = -8(%rbp)
    # nj = -16(%rbp)
    # nk = -24(%rbp)
    # nl = -32(%rbp)
    # nm = -40(%rbp)
    # E  = -48(%rbp)
    # A  = -56(%rbp)  -- but wait, we only subtracted 64, so max offset is -64
    # Let me use more space. subq $96, %rsp would be better.

    # Actually, let me just store them all:
    movq %rdi, -8(%rbp)      # ni
    movq %rsi, -16(%rbp)     # nj
    movq %rdx, -24(%rbp)     # nk
    movq %rcx, -32(%rbp)     # nl
    movq %r8,  -40(%rbp)     # nm
    movq %r9,  -48(%rbp)     # E
    movq 8(%rbp),  -56(%rbp)  # A
    movq 16(%rbp), -64(%rbp)  # B
    movq 24(%rbp), -72(%rbp)  # F
    movq 32(%rbp), -80(%rbp)  # C
    movq 40(%rbp), -88(%rbp)  # D
    movq 48(%rbp), -96(%rbp)  # G

    # =========================================================================
    # Part 1: E = A * B
    # A is ni x nk, B is nk x nj, E is ni x nj
    # =========================================================================
    movq -8(%rbp), %rdi       # ni
    testq %rdi, %rdi
    jle .L1_done
    movq -16(%rbp), %rsi      # nj
    testq %rsi, %rsi
    jle .L1_done
    movq -24(%rbp), %rdx      # nk
    testq %rdx, %rdx
    jle .L1_done

    movq -48(%rbp), %r9       # E
    movq -56(%rbp), %r12      # A
    movq -64(%rbp), %r13      # B

    xorl %eax, %eax
.L1_i:
    cmpq %rdi, %rax
    jge .L1_done

    movq %rax, %r10
    imulq %rdx, %r10          # r10 = i * nk
    movq %rax, %r11
    imulq %rsi, %r11          # r11 = i * nj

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
    # C is nj x nm, D is nm x nl, F is nj x nl
    # =========================================================================
    movq -16(%rbp), %rsi      # nj
    testq %rsi, %rsi
    jle .L2_done
    movq -32(%rbp), %rdx      # nl
    testq %rdx, %rdx
    jle .L2_done
    movq -40(%rbp), %r8       # nm

    movq -72(%rbp), %r14      # F
    movq -80(%rbp), %r15      # C
    movq -88(%rbp), %r10      # D

    xorl %eax, %eax
.L2_i:
    cmpq %rsi, %rax
    jge .L2_done

    movq %rax, %r11
    imulq %r8, %r11           # r11 = i * nm (C row base)
    movq %rax, %r13
    imulq %rdx, %r13          # r13 = i * nl (F row base)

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
    leaq (%r13, %rbx, 1), %rax
    movsd %xmm0, (%r14, %rax)

    incq %rbx
    jmp .L2_j
.L2_next_i2:
    incq %rax
    jmp .L2_i
.L2_done:

    # =========================================================================
    # Part 3: G = E * F
    # E is ni x nj, F is nj x nl, G is ni x nl
    # =========================================================================
    movq -8(%rbp), %rdi       # ni
    testq %rdi, %rdi
    jle .L3_done
    movq -16(%rbp), %rsi      # nj
    testq %rsi, %rsi
    jle .L3_done
    movq -32(%rbp), %rdx      # nl

    movq -48(%rbp), %r9       # E
    movq -72(%rbp), %r14      # F
    movq -96(%rbp), %r10      # G

    xorl %eax, %eax
.L3_i:
    cmpq %rdi, %rax
    jge .L3_done

    movq %rax, %r11
    imulq %rsi, %r11          # i * nj (E row base)
    movq %rax, %r13
    imulq %rdx, %r13          # i * nl (G row base)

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
    leaq (%r13, %rbx, 1), %rax
    movsd %xmm0, (%r10, %rax)

    incq %rbx
    jmp .L3_j
.L3_next_i3:
    incq %rax
    jmp .L3_i
.L3_done:

    # Restore and return
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
