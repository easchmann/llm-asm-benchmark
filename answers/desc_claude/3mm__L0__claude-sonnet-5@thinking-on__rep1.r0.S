.text
.globl mm3
.type mm3, @function
mm3:
    # Reserve local stack space for incoming arguments.
    # Layout (offsets from rsp after sub):
    #  0: ni    8: nj   16: nk   24: nl   32: nm
    # 40: E    48: A    56: B   64: F
    # 72: C    80: D    88: G
    sub $96, %rsp

    movq %rdi, 0(%rsp)    # ni
    movq %rsi, 8(%rsp)    # nj
    movq %rdx, 16(%rsp)   # nk
    movq %rcx, 24(%rsp)   # nl
    movq %r8,  32(%rsp)   # nm
    movq %r9,  40(%rsp)   # E

    # Stack args (A,B,F,C,D,G) were at 8,16,24,32,40,48 before sub;
    # after sub $96, they sit at +96.
    movq 104(%rsp), %rax
    movq %rax, 48(%rsp)   # A
    movq 112(%rsp), %rax
    movq %rax, 56(%rsp)   # B
    movq 120(%rsp), %rax
    movq %rax, 64(%rsp)   # F
    movq 128(%rsp), %rax
    movq %rax, 72(%rsp)   # C
    movq 136(%rsp), %rax
    movq %rax, 80(%rsp)   # D
    movq 144(%rsp), %rax
    movq %rax, 88(%rsp)   # G

    # ---------------- Loop 1: E = A * B ----------------
    xorq %r10, %r10            # i = 0
.L1_i:
    movq 0(%rsp), %rax
    cmpq %rax, %r10
    jge .L1_i_end

    xorq %r11, %r11            # j = 0
.L1_j:
    movq 8(%rsp), %rax
    cmpq %rax, %r11
    jge .L1_j_end

    xorpd %xmm0, %xmm0
    xorq %r9, %r9              # k = 0
.L1_k:
    movq 16(%rsp), %rax
    cmpq %rax, %r9
    jge .L1_k_end

    movq 48(%rsp), %rdi        # A
    movq 16(%rsp), %rax        # nk
    imulq %r10, %rax           # i*nk
    addq %r9, %rax             # i*nk+k
    movsd (%rdi,%rax,8), %xmm1

    movq 56(%rsp), %rsi        # B
    movq 8(%rsp), %rax         # nj
    imulq %r9, %rax            # k*nj
    addq %r11, %rax            # k*nj+j
    movsd (%rsi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .L1_k
.L1_k_end:

    movq 40(%rsp), %rdx        # E
    movq 8(%rsp), %rax         # nj
    imulq %r10, %rax           # i*nj
    addq %r11, %rax            # i*nj+j
    movsd %xmm0, (%rdx,%rax,8)

    incq %r11
    jmp .L1_j
.L1_j_end:

    incq %r10
    jmp .L1_i
.L1_i_end:

    # ---------------- Loop 2: F = C * D ----------------
    xorq %r10, %r10            # i = 0
.L2_i:
    movq 8(%rsp), %rax
    cmpq %rax, %r10
    jge .L2_i_end

    xorq %r11, %r11            # j = 0
.L2_j:
    movq 24(%rsp), %rax
    cmpq %rax, %r11
    jge .L2_j_end

    xorpd %xmm0, %xmm0
    xorq %r9, %r9              # k = 0
.L2_k:
    movq 32(%rsp), %rax
    cmpq %rax, %r9
    jge .L2_k_end

    movq 72(%rsp), %rdi        # C
    movq 32(%rsp), %rax        # nm
    imulq %r10, %rax           # i*nm
    addq %r9, %rax             # i*nm+k
    movsd (%rdi,%rax,8), %xmm1

    movq 80(%rsp), %rsi        # D
    movq 24(%rsp), %rax        # nl
    imulq %r9, %rax            # k*nl
    addq %r11, %rax            # k*nl+j
    movsd (%rsi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .L2_k
.L2_k_end:

    movq 64(%rsp), %rdx        # F
    movq 24(%rsp), %rax        # nl
    imulq %r10, %rax           # i*nl
    addq %r11, %rax            # i*nl+j
    movsd %xmm0, (%rdx,%rax,8)

    incq %r11
    jmp .L2_j
.L2_j_end:

    incq %r10
    jmp .L2_i
.L2_i_end:

    # ---------------- Loop 3: G = E * F ----------------
    xorq %r10, %r10            # i = 0
.L3_i:
    movq 0(%rsp), %rax
    cmpq %rax, %r10
    jge .L3_i_end

    xorq %r11, %r11            # j = 0
.L3_j:
    movq 24(%rsp), %rax
    cmpq %rax, %r11
    jge .L3_j_end

    xorpd %xmm0, %xmm0
    xorq %r9, %r9              # k = 0
.L3_k:
    movq 8(%rsp), %rax
    cmpq %rax, %r9
    jge .L3_k_end

    movq 40(%rsp), %rdi        # E
    movq 8(%rsp), %rax         # nj
    imulq %r10, %rax           # i*nj
    addq %r9, %rax             # i*nj+k
    movsd (%rdi,%rax,8), %xmm1

    movq 64(%rsp), %rsi        # F
    movq 24(%rsp), %rax        # nl
    imulq %r9, %rax            # k*nl
    addq %r11, %rax            # k*nl+j
    movsd (%rsi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .L3_k
.L3_k_end:

    movq 88(%rsp), %rdx        # G
    movq 24(%rsp), %rax        # nl
    imulq %r10, %rax           # i*nl
    addq %r11, %rax            # i*nl+j
    movsd %xmm0, (%rdx,%rax,8)

    incq %r11
    jmp .L3_j
.L3_j_end:

    incq %r10
    jmp .L3_i
.L3_i_end:

    add $96, %rsp
    ret
.size mm3, .-mm3
