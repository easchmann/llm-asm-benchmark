.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                   # align stack

    # Save arguments
    movq %rdi, -48(%rbp)            # ni
    movq %rsi, -40(%rbp)            # nj
    movq %rdx, -32(%rbp)            # nk
    movq %rcx, -24(%rbp)            # nl
    movq %r8, -16(%rbp)             # nm
    movq %r9, -8(%rbp)              # E

    # Move stack args (7th onward) to registers
    movq 16(%rbp), %r10             # A
    movq 24(%rbp), %r11             # B
    movq 32(%rbp), %r12             # F
    movq 40(%rbp), %r13             # C
    movq 48(%rbp), %r14             # D
    movq 56(%rbp), %r15             # G

    # Save extra pointers to indented positions for convenience
    movq %r10, -56(%rbp)            # A
    movq %r11, -64(%rbp)            # B
    movq %r12, -72(%rbp)            # F
    movq %r13, -80(%rbp)            # C
    movq %r14, -88(%rbp)            # D
    movq %r15, -96(%rbp)            # G

    # ---- First product: E = A * B (ni x nj) ----
    movq -48(%rbp), %rax            # ni
    movq -40(%rbp), %rbx            # nj
    imulq %rbx, %rax
    testq %rax, %rax
    je .L_done_first
    pxor %xmm0, %xmm0
    movq %rax, %rcx
    movq -8(%rbp), %rdi             # E
    rep stosq
    # Actually we only want to zero doubles, but easier use loop:
    # Since we'll overwrite all entries, but just zero for safety.
    movq -48(%rbp), %r8             # i
.L_first_i:
    movq -40(%rbp), %r9             # j
.L_first_j:
    # compute dot product
    pxor %xmm1, %xmm1
    movq -32(%rbp), %r10            # nk
    movq -8(%rbp), %r11             # E
    movq -56(%rbp), %r12            # A
    movq -64(%rbp), %r13            # B
    imulq %r9, %r11                 # E + i*nj + j offset
    addq %r9, %r11
    leaq (%r11,%r11,1), %r11        # index byte = 8 bytes
    leaq (%r12,%r8,%r8,1), %r14     # A + i*nk
    movq %r8, %rax
    imulq %r10, %rax
    leaq (%r12,%rax,8), %r14
    movq %r9, %rax
    imulq %r9, %r9                  # j*nj? no, wrong, do it properly
    # Better: compute pointer offsets
    movq %r8, %rax
    imulq %r10, %rax                # i*nk
    leaq (%r12,%rax,8), %r14
    movq %r9, %rax
    imulq %r13, %rax                # j for B? Actually B is k*nj + j
    # Need k loop
    xorl %ecx, %ecx                 # k
.L_first_k:
    movsd (%r14,%rcx,8), %xmm2      # A[i][k]
    movq %rcx, %rdx
    imulq %r9, %rdx                 # k*nj + j -> k*nj offset + j
    addq %r9, %rdx
    mulsd (%r13,%rdx,8), %xmm2
    addpd %xmm2, %xmm1
    incq %rcx
    cmpq %r10, %rcx
    jl .L_first_k
    movsd %xmm1, (%r11)
    decq %r9
    jns .L_first_j
    decq %r8
    jns .L_first_i
.L_done_first:

    # ---- Second product: F = C * D (nj x nl) ----
    movq -40(%rbp), %rax            # ni? nj
    movq -24(%rbp), %rbx            # nl
    imulq %rbx, %rax
    testq %rax, %rax
    je .L_done_second
    # zero F? We'll just compute all entries.
    movq -72(%rbp), %rdi
    movq %rax, %rcx
    xorl %eax, %eax
    rep stosq
    movq -40(%rbp), %r8             # i over nj
.L_second_i:
    movq -24(%rbp), %r9             # j over nl
.L_second_j:
    pxor %xmm1, %xmm1
    movq -16(%rbp), %r10            # nm
    movq -72(%rbp), %r11            # F
    movq -80(%rbp), %r12            # C
    movq -88(%rbp), %r13            # D
    # pointer to F[i*nl + j]
    movq %r8, %rax
    imulq %r9, %rax                 # wait, wrong: need i*nl + j
    # Actually use nl multiply
    movq %r8, %rax
    imulq %r9, %rax
    movq %rax, %rcx                 # i*nl
    addq %r9, %rcx                  # j
    leaq (%r11,%rcx,8), %r14
    # C pointer
    movq %r8, %rax
    imulq %r10, %rax                # i*nm
    leaq (%r12,%rax,8), %r15
    xorl %ecx, %ecx                 # k
.L_second_k:
    movsd (%r15,%rcx,8), %xmm2      # C[i][k]
    movq %rcx, %rdx
    imulq %r9, %rdx                 # k*nl + j offset
    addq %r9, %rdx
    mulsd (%r13,%rdx,8), %xmm2
    addpd %xmm2, %xmm1
    incq %rcx
    cmpq %r10, %rcx
    jl .L_second_k
    movsd %xmm1, (%r14)
    decq %r9
    jns .L_second_j
    decq %r8
    jns .L_second_i
.L_done_second:

    # ---- Third product: G = E * F (ni x nl) ----
    movq -48(%rbp), %rax            # ni
    movq -24(%rbp), %rbx            # nl
    imulq %rbx, %rax
    testq %rax, %rax
    je .L_done_third
    movq -96(%rbp), %rdi            # G
    xorl %eax, %eax
    movq %rax, %rcx
    rep stosq
    movq -48(%rbp), %r8             # i
.L_third_i:
    movq -24(%rbp), %r9             # j
.L_third_j:
    pxor %xmm1, %xmm1
    movq -40(%rbp), %r10            # nj (inner)
    movq -8(%rbp), %r11             # E
    movq -72(%rbp), %r12            # F
    # pointer to G[i*nl + j]
    movq %r8, %rax
    imulq %r9, %rax
    movq %rax, %rcx
    addq %r9, %rcx
    leaq (%r15,%rcx,8), %r13        # careful: r15 is G already? We use r13 pointer.
    movq %r8, %rax
    imulq %r9, %rax
    addq %r9, %rax
    leaq (%r11,%rax,8), %r14        # E + i*nj (but we need per k*?)
    # Actually E row pointer:
    movq %r8, %rax
    imulq %r10, %rax                # i*nj
    leaq (%r11,%rax,8), %r14
    movq %r9, %rdx                  # j for F col
    # F row pointer
    # F is nj x nl
    xorl %ecx, %ecx                 # k
.L_third_k:
    movsd (%r14,%rcx,8), %xmm2      # E[i][k]
    movq %rcx, %rax
    imulq %r9, %rax                 # k*nl + j
    addq %r9, %rax
    mulsd (%r12,%rax,8), %xmm2
    addpd %xmm2, %xmm1
    incq %rcx
    cmpq %r10, %rcx
    jl .L_third_k
    movsd %xmm1, (%r13)
    decq %r9
    jns .L_third_j
    decq %r8
    jns .L_third_i
.L_done_third:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
