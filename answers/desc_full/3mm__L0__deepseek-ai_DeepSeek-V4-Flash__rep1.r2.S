.text
.globl mm3
mm3:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    # Save dimensions in callee-saved regs
    movq    %rdi, %r14       # ni
    movq    %rsi, %r13       # nj
    movq    %rdx, %r12       # nk
    movq    %rcx, %r11       # nl
    movq    %r8,  %r10       # nm

    # Pointers (already in regs, but we need to keep E, A, B, F, C, D, G)
    movq    %r9,  %r15       # E
    movq    16(%rbp), %rbx   # A
    movq    24(%rbp), %r9    # B

    # We'll store F, C, D, G later if needed.
    # For now, we'll load in the loops from stack.

    # ---------------------------------------------------------
    # Compute E = A * B   (ni x nj)
    # ---------------------------------------------------------
    xorl    %eax, %eax       # i = 0
.L_loop_i:
    cmpq    %r14, %rax
    jge     .L_end_i
    xorl    %ecx, %ecx       # j = 0
.L_loop_j:
    cmpq    %r13, %rcx
    jge     .L_next_i

    movq    %rax, %rdx
    imulq   %r13, %rdx
    addq    %rcx, %rdx
    leaq    (%r15,%rdx,8), %rsi   # &E[i][j]

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    xorl    %edi, %edi      # k = 0
.L_loop_k1:
    cmpq    %r12, %rdi
    jge     .L_end_k1

    # A[i * nk + k]
    movq    %rax, %rsi
    imulq   %r12, %rsi
    addq    %rdi, %rsi
    movq    16(%rbp), %r8   # A pointer
    movsd   (%r8,%rsi,8), %xmm1

    # B[k * nj + j]
    movq    %rdi, %rsi
    imulq   %r13, %rsi
    addq    %rcx, %rsi
    movq    24(%rbp), %r8   # B pointer
    movsd   (%r8,%rsi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdi
    jmp     .L_loop_k1
.L_end_k1:
    vmovsd  %xmm0, (%r15,%rdx,8)
    incq    %rcx
    jmp     .L_loop_j
.L_next_i:
    incq    %rax
    jmp     .L_loop_i
.L_end_i:

    # ---------------------------------------------------------
    # Compute F = C * D   (nj x nl)
    # ---------------------------------------------------------
    xorl    %eax, %eax       # i (nj rows)
.L_loop_i2:
    cmpq    %r13, %rax
    jge     .L_end_i2
    xorl    %ecx, %ecx       # j
.L_loop_j2:
    cmpq    %r11, %rcx
    jge     .L_next_i2

    movq    %rax, %rdx
    imulq   %r11, %rdx
    addq    %rcx, %rdx
    # F pointer is at 32(%rbp)
    movq    32(%rbp), %rsi
    leaq    (%rsi,%rdx,8), %rsi

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    xorl    %edi, %edi      # k
.L_loop_k2:
    cmpq    %r10, %rdi
    jge     .L_end_k2

    # C[i * nm + k]  at 40(%rbp)
    movq    %rax, %rsi
    imulq   %r10, %rsi
    addq    %rdi, %rsi
    movq    40(%rbp), %r8
    movsd   (%r8,%rsi,8), %xmm1

    # D[k * nl + j]  at 48(%rbp)
    movq    %rdi, %rsi
    imulq   %r11, %rsi
    addq    %rcx, %rsi
    movq    48(%rbp), %r8
    movsd   (%r8,%rsi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdi
    jmp     .L_loop_k2
.L_end_k2:
    movq    32(%rbp), %rsi
    vmovsd  %xmm0, (%rsi,%rdx,8)

    incq    %rcx
    jmp     .L_loop_j2
.L_next_i2:
    incq    %rax
    jmp     .L_loop_i2
.L_end_i2:

    # ---------------------------------------------------------
    # Compute G = E * F   (ni x nl)
    # ---------------------------------------------------------
    xorl    %eax, %eax
.L_loop_i3:
    cmpq    %r14, %rax
    jge     .L_end_i3
    xorl    %ecx, %ecx
.L_loop_j3:
    cmpq    %r11, %rcx
    jge     .L_next_i3

    movq    %rax, %rdx
    imulq   %r11, %rdx
    addq    %rcx, %rdx
    movq    56(%rbp), %r9   # G pointer
    leaq    (%r9,%rdx,8), %rsi

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    xorl    %edi, %edi      # k
.L_loop_k3:
    cmpq    %r13, %rdi
    jge     .L_end_k3

    # E[i * nj + k]
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rdi, %rsi
    movsd   (%r15,%rsi,8), %xmm1

    # F[k * nl + j]  pointer at 32(%rbp)
    movq    %rdi, %rsi
    imulq   %r11, %rsi
    addq    %rcx, %rsi
    movq    32(%rbp), %r8
    movsd   (%r8,%rsi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdi
    jmp     .L_loop_k3
.L_end_k3:
    movq    56(%rbp), %r9
    vmovsd  %xmm0, (%r9,%rdx,8)

    incq    %rcx
    jmp     .L_loop_j3
.L_next_i3:
    incq    %rax
    jmp     .L_loop_i3
.L_end_i3:

    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

.section .note.GNU-stack,"",@progbits
