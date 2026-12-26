.section .text
.balign 16
.globl bicg
.type bicg, @function
bicg:
    # System V AMD64 ABI:
    # RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p, [RSP+8] = r (after saving RBX, R12-R15, RBP)
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = s
    movq    %r8,  %r14        # r14 = q
    movq    %r9,  %r15        # r15 = p
    movq    16(%rbp), %r8     # r8  = r (6 pushes: rbp, rbx, r12, r13, r14, r15 = 48 bytes; rbp+48-32=rbp+16)

    # Check m > 0 and n > 0 (problem guarantees >=1, but be safe)
    testq   %r10, %r10
    jle     .L_end
    testq   %r11, %r11
    jle     .L_end

    # Initialize s[0..m-1] = 0
    xorl    %eax, %eax
    movq    %r10, %rcx        # count = m
    movq    %r13, %rdi        # dest = s
    rep stosq                 # store 64-bit zeros

    # Main loop over i = 0..n-1
    xorq    %rax, %rax        # i = 0
.L_outer:
    cmpq    %r11, %rax
    jge     .L_end

    # Load r[i] into a register we preserve across the q-computation
    vmovsd  (%r8,%rax,8), %xmm15   # xmm15 = r[i] (callee-saved, survives q-loop)

    # Pointers for row i
    imulq   %r10, %rax, %rdx       # rdx = i * m
    leaq    (%r12,%rdx,8), %rsi    # rsi = &A[i*m]
    leaq    (%r15), %rdi           # rdi = p
    leaq    (%r13), %rbx           # rbx = s

    # --- Compute q[i] = sum_j A[i][j] * p[j] ---
    vxorpd  %xmm0, %xmm0, %xmm0    # sum0
    vxorpd  %xmm1, %xmm1, %xmm1    # sum1
    vxorpd  %xmm2, %xmm2, %xmm2    # sum2
    vxorpd  %xmm3, %xmm3, %xmm3    # sum3

    movq    %r10, %rcx
    shrq    $3, %rcx               # rcx = m / 8
    jz      .L_q_scalar

.L_q_vec8:
    vmovupd (%rsi), %xmm4
    vmovupd 16(%rsi), %xmm5
    vmovupd 32(%rsi), %xmm6
    vmovupd 48(%rsi), %xmm7
    vmovupd (%rdi), %xmm8
    vmovupd 16(%rdi), %xmm9
    vmovupd 32(%rdi), %xmm10
    vmovupd 48(%rdi), %xmm11

    vmulpd  %xmm8, %xmm4, %xmm4
    vmulpd  %xmm9, %xmm5, %xmm5
    vmulpd  %xmm10, %xmm6, %xmm6
    vmulpd  %xmm11, %xmm7, %xmm7

    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm1, %xmm1
    vaddpd  %xmm6, %xmm2, %xmm2
    vaddpd  %xmm7, %xmm3, %xmm3

    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rcx
    jnz     .L_q_vec8

    # Horizontal reduction of 4 xmm registers
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_q_scalar:
    # Remainder m % 8
    movq    %r10, %rcx
    andq    $7, %rcx
    jz      .L_q_done
.L_q_rem:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_q_rem
.L_q_done:
    vmovsd  %xmm0, (%r14,%rax,8)   # q[i] = sum

    # --- Update s[j] += r[i] * A[i][j] for all j ---
    # r[i] is preserved in xmm15
    vmovapd %xmm15, %xmm10
    vmovapd %xmm15, %xmm11
    vmovapd %xmm15, %xmm12
    vmovapd %xmm15, %xmm13

    # Reset row pointer
    leaq    (%r12,%rdx,8), %rsi    # rsi = &A[i*m]

    movq    %r10, %rcx
    shrq    $2, %rcx               # rcx = m / 4
    jz      .L_s_scalar

.L_s_vec4:
    vmovupd (%rsi), %xmm0
    vmovupd 16(%rsi), %xmm1
    vmovupd 32(%rsi), %xmm2
    vmovupd 48(%rsi), %xmm3

    vmulpd  %xmm10, %xmm0, %xmm0
    vmulpd  %xmm11, %xmm1, %xmm1
    vmulpd  %xmm12, %xmm2, %xmm2
    vmulpd  %xmm13, %xmm3, %xmm3

    vaddpd  (%rbx), %xmm0, %xmm0
    vaddpd  16(%rbx), %xmm1, %xmm1
    vaddpd  32(%rbx), %xmm2, %xmm2
    vaddpd  48(%rbx), %xmm3, %xmm3

    vmovupd %xmm0, (%rbx)
    vmovupd %xmm1, 16(%rbx)
    vmovupd %xmm2, 32(%rbx)
    vmovupd %xmm3, 48(%rbx)

    addq    $32, %rsi
    addq    $32, %rbx
    decq    %rcx
    jnz     .L_s_vec4

.L_s_scalar:
    movq    %r10, %rcx
    andq    $3, %rcx
    jz      .L_s_done
.L_s_rem:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%rbx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)
    addq    $8, %rsi
    addq    $8, %rbx
    decq    %rcx
    jnz     .L_s_rem
.L_s_done:

    incq    %rax
    jmp     .L_outer

.L_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg
