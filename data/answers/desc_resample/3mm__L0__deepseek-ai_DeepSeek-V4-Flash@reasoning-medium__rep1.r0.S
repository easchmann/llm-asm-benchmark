.globl mm3
.type mm3, @function
.text
mm3:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $144, %rsp    # allocate space for locals, align stack to 16

    # Save arguments to local slots
    movq %rdi, -48(%rbp)    # ni
    movq %rsi, -56(%rbp)    # nj
    movq %rdx, -64(%rbp)    # nk
    movq %rcx, -72(%rbp)    # nl
    movq %r8,  -80(%rbp)    # nm
    movq %r9,  -88(%rbp)    # E
    movq 16(%rbp), %rax
    movq %rax, -96(%rbp)    # A
    movq 24(%rbp), %rax
    movq %rax, -104(%rbp)   # B
    movq 32(%rbp), %rax
    movq %rax, -112(%rbp)   # F
    movq 40(%rbp), %rax
    movq %rax, -120(%rbp)   # C
    movq 48(%rbp), %rax
    movq %rax, -128(%rbp)   # D
    movq 56(%rbp), %rax
    movq %rax, -136(%rbp)   # G

    # ---- Compute E = A * B ----
    movq -48(%rbp), %r12    # ni
    movq -56(%rbp), %r13    # nj
    movq -64(%rbp), %r14    # nk
    movq -88(%rbp), %r15    # E
    movq -96(%rbp), %r8     # A
    movq -104(%rbp), %r9    # B

    xorq %r10, %r10         # i = 0
.L1_i_loop:
    cmpq %r12, %r10
    jge  .L1_i_done
    xorq %r11, %r11         # j = 0
.L1_j_loop:
    cmpq %r13, %r11
    jge  .L1_j_done
    xorpd %xmm0, %xmm0      # sum = 0.0
    xorq %rcx, %rcx         # k = 0
.L1_k_loop:
    cmpq %r14, %rcx
    jge  .L1_k_done
    # A[i*nk + k]
    movq %r10, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    # B[k*nj + j]
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%r9,%rax,8), %xmm2
    mulsd %xmm2, %xmm1      # a*b
    addsd %xmm1, %xmm0      # sum += a*b
    incq %rcx
    jmp  .L1_k_loop
.L1_k_done:
    # E[i*nj + j] = sum
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd %xmm0, (%r15,%rax,8)
    incq %r11
    jmp  .L1_j_loop
.L1_j_done:
    incq %r10
    jmp  .L1_i_loop
.L1_i_done:

    # ---- Compute F = C * D ----
    movq -56(%rbp), %r12    # nj
    movq -80(%rbp), %r14    # nm
    movq -72(%rbp), %r13    # nl
    movq -112(%rbp), %r15   # F
    movq -120(%rbp), %r8    # C
    movq -128(%rbp), %r9    # D

    xorq %r10, %r10         # i = 0
.L2_i_loop:
    cmpq %r12, %r10
    jge  .L2_i_done
    xorq %r11, %r11         # j = 0
.L2_j_loop:
    cmpq %r13, %r11
    jge  .L2_j_done
    xorpd %xmm0, %xmm0      # sum = 0.0
    xorq %rcx, %rcx         # k = 0
.L2_k_loop:
    cmpq %r14, %rcx
    jge  .L2_k_done
    # C[i*nm + k]
    movq %r10, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    # D[k*nl + j]
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%r9,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp  .L2_k_loop
.L2_k_done:
    # F[i*nl + j] = sum
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd %xmm0, (%r15,%rax,8)
    incq %r11
    jmp  .L2_j_loop
.L2_j_done:
    incq %r10
    jmp  .L2_i_loop
.L2_i_done:

    # ---- Compute G = E * F ----
    movq -48(%rbp), %r12    # ni
    movq -56(%rbp), %r14    # nj
    movq -72(%rbp), %r13    # nl
    movq -136(%rbp), %r15   # G
    movq -88(%rbp), %r8     # E
    movq -112(%rbp), %r9    # F

    xorq %r10, %r10         # i = 0
.L3_i_loop:
    cmpq %r12, %r10
    jge  .L3_i_done
    xorq %r11, %r11         # j = 0
.L3_j_loop:
    cmpq %r13, %r11
    jge  .L3_j_done
    xorpd %xmm0, %xmm0      # sum = 0.0
    xorq %rcx, %rcx         # k = 0
.L3_k_loop:
    cmpq %r14, %rcx
    jge  .L3_k_done
    # E[i*nj + k]
    movq %r10, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    # F[k*nl + j]
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%r9,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp  .L3_k_loop
.L3_k_done:
    # G[i*nl + j] = sum
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd %xmm0, (%r15,%rax,8)
    incq %r11
    jmp  .L3_j_loop
.L3_j_done:
    incq %r10
    jmp  .L3_i_loop
.L3_i_done:

    # Epilogue
    addq $144, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
