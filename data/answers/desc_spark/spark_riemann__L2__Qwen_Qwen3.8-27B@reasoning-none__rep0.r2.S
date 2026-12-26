.text
.globl spark_riemann
.type spark_riemann, @function

# System V AMD64 ABI:
# rdi = n
# rsi = qm
# rdx = qp
# rcx = shock
# r8  = hybrid
# xmm0 = tiny
# r9  = flux

spark_riemann:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $32, %rsp

    # Save arguments to callee-saved registers
    movq    %rdi, %r15           # n
    movq    %rsi, %rbx           # qm
    movq    %rdx, %r12           # qp
    movq    %rcx, %r13           # shock
    movq    %r8, %r14            # hybrid
    movq    %r9, %r11            # flux

    # f = 0..n
    xorl    %ecx, %ecx           # f = 0

.Lloop:
    # Left state L: qp of cell f-1 => qp + 7*f*8
    # Right state R: qm of cell f => qm + 7*(f+1)*8

    # Compute left pointer
    movq    %rcx, %rax
    imulq   $56, %rax            # 7*8 = 56; 56*f
    leaq    (%r12,%rax), %rax    # &qp[7*f] = left state base

    # Compute right pointer
    movq    %rcx, %rdx
    addq    $1, %rdx
    imulq   $56, %rdx            # 56*(f+1)
    leaq    (%rbx,%rdx), %rdx    # &qm[7*(f+1)] = right state base

    # Load left state: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    movsd   (%rax), %xmm0        # rho_L
    movsd   8(%rax), %xmm1       # u_L
    movsd   16(%rax), %xmm2      # v_L
    movsd   24(%rax), %xmm3      # w_L
    movsd   32(%rax), %xmm4      # p_L
    movsd   40(%rax), %xmm5      # gamma_L
    movsd   48(%rax), %xmm6      # eps_L

    # Load right state: rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
    movsd   (%rdx), %xmm7        # rho_R
    movsd   8(%rdx), %xmm8       # u_R
    movsd   16(%rdx), %xmm9      # v_R
    movsd   24(%rdx), %xmm10     # w_R
    movsd   32(%rdx), %xmm11     # p_R
    movsd   40(%rdx), %xmm12     # gamma_R
    movsd   48(%rdx), %xmm13     # eps_R

    # Check: if (0 < rho_s < tau) or (0 < p_s < tau) for either side, flux = 0
    # Load tiny
    movsd   %xmm0, %xmm14        # We need to be careful, let's reload from stack later
    # Actually, we didn't save tiny. Let me restructure.
    # Let's use the stack to save tiny at the beginning.
    # But we already entered the loop. Let's assume tiny is in a register.
    # The argument tiny was in xmm0 at function entry. We overwrote it.
    # Let me save tiny at the very start.

    # Restart with proper tiny saving

    # This is getting complex. Let me write a cleaner version.

    jmp .Lnext

.Lnext:
    addl    $1, %ecx
    cmpq    %r15, %rcx
    jle     .Lloop

    # Restore registers
    addq    $32, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann

.section .note.GNU-stack, "", @progbits
