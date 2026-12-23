.text
.globl mm3
.type mm3, @function

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # 6 pushes = 48 bytes. Incoming stack args (A,B,F,C,D,G) were at
    # 8,16,24,32,40,48 relative to rsp at entry; now at +48 => 56,64,72,80,88,96
    sub $64, %rsp
    # Frame layout (relative to current rsp), offsets 0..63:
    #  0: ni
    #  8: nj
    # 16: nk
    # 24: nl
    # 32: nm
    # 40: E
    # 48: A
    # 56: B
    # (F, C, D, G kept in registers r15,r14,r13,r12 below; need rbp for one more)
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8,  32(%rsp)
    movq %r9,  40(%rsp)

    # original stack args now at rsp+64(frame)+48(pushes)+8.. = rsp+120,128,136,144,152,160? 
    # Let's recompute precisely:
    # At function entry (before any push), return address at 0(%rsp_entry),
    # args A..G at 8,16,24,32,40,48 (%rsp_entry).
    # We pushed 6 regs (48 bytes) then sub 64 => current rsp = rsp_entry - 48 - 64 = rsp_entry - 112
    # So rsp_entry = current_rsp + 112
    # A is at rsp_entry+8 = current_rsp + 120
    movq 120(%rsp), %rax   # A
    movq %rax, 48(%rsp)
    movq 128(%rsp), %rax   # B
    movq %rax, 56(%rsp)
    movq 136(%rsp), %r15   # F
    movq 144(%rsp), %r14   # C
    movq 152(%rsp), %r13   # D
    movq 160(%rsp), %r12   # G

    #================================================
    # Loop 1: E[i*nj+j] = sum_k A[i*nk+k]*B[k*nj+j]
    #================================================
    movq 0(%rsp), %r10     # ni
    movq 8(%rsp), %r11     # nj
    movq 16(%rsp), %rbp    # nk
    movq 40(%rsp), %rbx    # E
    movq 48(%rsp), %rcx    # A
    movq 56(%rsp), %rdx    # B

    xorq %rax, %rax            # i
.L1_i:
    cmpq %r10, %rax
    jge .L1_done
    xorq %rsi, %rsi            # j
.L1_j:
    cmpq %r11, %rsi
    jge .L1_jdone

    xorpd %xmm0, %xmm0
    xorq %rdi, %rdi            # k
.L1_k:
    cmpq %rbp, %rdi
    jge .L1_kdone

    movq %rax, %r8             # i*nk + k
    imulq %rbp, %r8
    addq %rdi, %r8
    movsd (%rcx,%r8,8), %xmm1

    movq %rdi, %r9             # k*nj + j
    imulq %r11, %r9
    addq %rsi, %r9
    movsd (%rdx,%r9,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdi
    jmp .L1_k
.L1_kdone:
    movq %rax, %r8             # i*nj + j
    imulq %r11, %r8
    addq %rsi, %r8
    movsd %xmm0, (%rbx,%r8,8)

    incq %rsi
    jmp .L1_j
.L1_jdone:
    incq %rax
    jmp .L1_i
.L1_done:

    #================================================
    # Loop 2: F[i*nl+j] = sum_k C[i*nm+k]*D[k*nl+j]
    #================================================
    movq 8(%rsp), %r10     # nj  (outer loop count)
    movq 24(%rsp), %r11    # nl
    movq 32(%rsp), %rbp    # nm
    movq %r15, %rbx        # F
    movq %r14, %rcx        # C
    movq %r13, %rdx        # D

    xorq %rax, %rax            # i
.L2_i:
    cmpq %r10, %rax
    jge .L2_done
    xorq %rsi, %rsi            # j
.L2_j:
    cmpq %r11, %rsi
    jge .L2_jdone

    xorpd %xmm0, %xmm0
    xorq %rdi, %rdi            # k
.L2_k:
    cmpq %rbp, %rdi
    jge .L2_kdone

    movq %rax, %r8             # i*nm + k
    imulq %rbp, %r8
    addq %rdi, %r8
    movsd (%rcx,%r8,8), %xmm1

    movq %rdi, %r9             # k*nl + j
    imulq %r11, %r9
    addq %rsi, %r9
    movsd (%rdx,%r9,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdi
    jmp .L2_k
.L2_kdone:
    movq %rax, %r8             # i*nl + j
    imulq %r11, %r8
    addq %rsi, %r8
    movsd %xmm0, (%rbx,%r8,8)

    incq %rsi
    jmp .L2_j
.L2_jdone:
    incq %rax
    jmp .L2_i
.L2_done:

    #================================================
    # Loop 3: G[i*nl+j] = sum_k E[i*nj+k]*F[k*nl+j]
    #================================================
    movq 0(%rsp), %r10      # ni
    movq 8(%rsp), %r11      # nj
    movq 24(%rsp), %rbp     # nl
    movq 40(%rsp), %rcx     # E
    movq %r15, %rdx         # F
    movq %r12, %rbx         # G

    xorq %rax, %rax            # i
.L3_i:
    cmpq %r10, %rax
    jge .L3_done
    xorq %rsi, %rsi            # j
.L3_j:
    cmpq %rbp, %rsi
    jge .L3_jdone

    xorpd %xmm0, %xmm0
    xorq %rdi, %rdi            # k
.L3_k:
    cmpq %r11, %rdi
    jge .L3_kdone

    movq %rax, %r8              # i*nj + k
    imulq %r11, %r8
    addq %rdi, %r8
    movsd (%rcx,%r8,8), %xmm1

    movq %rdi, %r9               # k*nl + j
    imulq %rbp, %r9
    addq %rsi, %r9
    movsd (%rdx,%r9,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdi
    jmp .L3_k
.L3_kdone:
    movq %rax, %r8               # i*nl + j
    imulq %rbp, %r8
    addq %rsi, %r8
    movsd %xmm0, (%rbx,%r8,8)

    incq %rsi
    jmp .L3_j
.L3_jdone:
    incq %rax
    jmp .L3_i
.L3_done:

    add $64, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size mm3, .-mm3
