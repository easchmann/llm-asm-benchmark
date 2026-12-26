.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $160, %rsp

    # Save callee-saved registers
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)

    # Save sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    movq %rdi, -48(%rbp)
    movq %rsi, -56(%rbp)
    movq %rdx, -64(%rbp)
    movq %rcx, -72(%rbp)
    movq %r8,  -80(%rbp)

    # Save pointers: r9=E, stack args A B F C D G
    movq %r9,       -88(%rbp)
    movq 16(%rbp), %rax
    movq %rax,      -96(%rbp)
    movq 24(%rbp), %rax
    movq %rax,      -104(%rbp)
    movq 32(%rbp), %rax
    movq %rax,      -112(%rbp)
    movq 40(%rbp), %rax
    movq %rax,      -120(%rbp)
    movq 48(%rbp), %rax
    movq %rax,      -128(%rbp)
    movq 56(%rbp), %rax
    movq %rax,      -136(%rbp)

    # ==================== E = A * B  (ni x nk) * (nk x nj) -> ni x nj ====================
    movq -96(%rbp),  %rax    # A
    movq -104(%rbp), %rbx    # B
    movq -88(%rbp),  %r9     # E
    movq -48(%rbp),  %rdi    # ni
    movq -56(%rbp),  %rsi    # nj
    movq -64(%rbp),  %rdx    # nk
    movq %rsi, %r8
    shlq $3, %r8             # r8 = nj*8

    xorq %r10, %r10
.e_i:
    cmpq %rdi, %r10
    jae  .e_done
    movq %rdx, %r14
    imulq %r10, %r14
    shlq $3, %r14
    addq %rax, %r14          # r14 = &A[i][0]
    movq %rsi, %r15
    imulq %r10, %r15
    shlq $3, %r15
    addq %r9, %r15           # r15 = &E[i][0]
    xorq %r11, %r11
.e_j:
    cmpq %rsi, %r11
    jae  .e_ni
    movq %r14, %r12
    leaq (%rbx, %r11, 8), %r13
    xorl %ecx, %ecx
    xorpd %xmm0, %xmm0
.e_k:
    cmpq %rdx, %rcx
    jae  .e_st
    movsd (%r12), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r12
    addq %r8, %r13
    addq $1, %rcx
    jmp  .e_k
.e_st:
    movsd %xmm0, (%r15, %r11, 8)
    addq $1, %r11
    jmp  .e_j
.e_ni:
    addq $1, %r10
    jmp  .e_i
.e_done:

    # ==================== F = C * D  (nj x nm) * (nm x nl) -> nj x nl ====================
    movq -120(%rbp), %rax    # C
    movq -128(%rbp), %rbx    # D
    movq -112(%rbp), %r9     # F
    movq -56(%rbp),  %rdi    # nj
    movq -80(%rbp),  %rsi    # nm
    movq -72(%rbp),  %rdx    # nl
    movq %rdx, %r8
    shlq $3, %r8

    xorq %r10, %r10
.f_i:
    cmpq %rdi, %r10
    jae  .f_done
    movq %rsi, %r14
    imulq %r10, %r14
    shlq $3, %r14
    addq %rax, %r14          # r14 = &C[i][0]
    movq %rdx, %r15
    imulq %r10, %r15
    shlq $3, %r15
    addq %r9, %r15           # r15 = &F[i][0]
    xorq %r11, %r11
.f_j:
    cmpq %rdx, %r11
    jae  .f_ni
    movq %r14, %r12
    leaq (%rbx, %r11, 8), %r13
    xorl %ecx, %ecx
    xorpd %xmm0, %xmm0
.f_k:
    cmpq %rsi, %rcx
    jae  .f_st
    movsd (%r12), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r12
    addq %r8, %r13
    addq $1, %rcx
    jmp  .f_k
.f_st:
    movsd %xmm0, (%r15, %r11, 8)
    addq $1, %r11
    jmp  .f_j
.f_ni:
    addq $1, %r10
    jmp  .f_i
.f_done:

    # ==================== G = E * F  (ni x nj) * (nj x nl) -> ni x nl ====================
    movq -88(%rbp),  %rax    # E
    movq -112(%rbp), %rbx    # F
    movq -136(%rbp), %r9     # G
    movq -48(%rbp),  %rdi    # ni
    movq -56(%rbp),  %rsi    # nj
    movq -72(%rbp),  %rdx    # nl
    movq %rdx, %r8
    shlq $3, %r8

    xorq %r10, %r10
.g_i:
    cmpq %rdi, %r10
    jae  .g_done
    movq %rsi, %r14
    imulq %r10, %r14
    shlq $3, %r14
    addq %rax, %r14          # r14 = &E[i][0]
    movq %rdx, %r15
    imulq %r10, %r15
    shlq $3, %r15
    addq %r9, %r15           # r15 = &G[i][0]
    xorq %r11, %r11
.g_j:
    cmpq %rdx, %r11
    jae  .g_ni
    movq %r14, %r12
    leaq (%rbx, %r11, 8), %r13
    xorl %ecx, %ecx
    xorpd %xmm0, %xmm0
.g_k:
    cmpq %rsi, %rcx
    jae  .g_st
    movsd (%r12), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r12
    addq %r8, %r13
    addq $1, %rcx
    jmp  .g_k
.g_st:
    movsd %xmm0, (%r15, %r11, 8)
    addq $1, %r11
    jmp  .g_j
.g_ni:
    addq $1, %r10
    jmp  .g_i
.g_done:

    # Restore callee-saved registers
    movq -8(%rbp),  %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15

    leave
    ret
.size mm3, .-mm3
