    .globl trmm
    .text
    .p2align 4

trmm:
    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    # rbx = column index j (for scalar tail)
    # r12 = n & -4 (vector part length)
    movq    %rsi, %r12
    andq    $-4, %r12

    # ymm0 = alpha broadcast
    vmovsd  %xmm0, %xmm0  # ensure xmm0 is alpha (already is)
    vbroadcastsd %xmm0, %ymm0

    # r9 = row index i
    movq    $0, %r9

    # main loop over i
.Louter:
    # r8 = pointer to row i of B = B + 8*n*i
    leaq    (%rcx, %r9, %rsi*8), %r8

    # inner loop over k from i+1 to m-1
    # r11 = k
    leaq    1(%r9), %r11

.Linner:
    # if k >= m, break
    cmpq    %rdi, %r11
    jge     .Lscale

    # r10 = pointer to row k of B = B + 8*n*k
    leaq    (%rcx, %r11, %rsi*8), %r10

    # rax = pointer to A[k][i] = A + 8*(k*m + i)
    # We compute: 8*(k*m + i) = 8*k*m + 8*i
    # leaq with scaling: we need 8*k*m. Since m is in rdi, we can do:
    #   tmp = k * m  (multiply)
    #   rax = A + 8*tmp + 8*i
    imulq   %rdi, %r11
    leaq    (%rdx, %r11, 8, %r9, 8), %rax  # A + 8*(k*m) + 8*i

    # Broadcast A[k][i] into ymm2
    vbroadcastsd (%rax), %ymm2

    # Vector part: j < r12, step 4
    # We need to iterate j from 0 to r12-1 in steps of 4
    movq    $0, %rbx

.Lvecloop:
    cmpq    %r12, %rbx
    jge     .Lscalartail

    # r8 + 8*rbx = &B[i][j]
    # r10 + 8*rbx = &B[k][j]
    leaq    (%r8, %rbx, 8), %rax   # &B[i][j]
    leaq    (%r10, %rbx, 8), %rcx  # &B[k][j] -- wait, rcx is B base. Use a different reg.

    # Actually, let me use rdx? No, rdx is A. Let me use r14 and r15.
    # Let me rethink register allocation. We need:
    #   r8 = &B[i]
    #   r10 = &B[k]
    #   For vector ops, we can just use r8 and r10 with rbx offset directly.
    # Let me use vmovupd with memory addressing.

    # Load B[k][j..j+3] into ymm3
    vmovupd (%r10, %rbx, 8), %ymm3
    # Multiply by A[k][i] broadcast in ymm2
    vmulpd  %ymm2, %ymm3, %ymm3
    # Load B[i][j..j+3] into ymm4
    vmovupd (%r8, %rbx, 8), %ymm4
    # Add
    vaddpd  %ymm3, %ymm4, %ymm4
    # Store back to B[i][j..j+3]
    vmovupd %ymm4, (%r8, %rbx, 8)

    # Advance rbx by 4
    leaq    4(%rbx), %rbx
    jmp     .Lvecloop

.Lscalartail:
    # Scalar tail: for j from r12 to n-1
    # rbx starts at r12
    movq    %r12, %rbx

.Lscalartail_loop:
    cmpq    %rsi, %rbx
    jge     .Lnextk

    # Load B[k][j]
    vmovsd  (%r10, %rbx, 8), %xmm3
    # Multiply by A[k][i]
    vmulsd  %ymm2, %xmm3, %xmm3
    # Load B[i][j]
    vmovsd  (%r8, %rbx, 8), %xmm4
    # Add
    vaddsd  %xmm3, %xmm4, %xmm4
    # Store
    vmovsd  %xmm4, (%r8, %rbx, 8)

    leaq    1(%rbx), %rbx
    jmp     .Lscalartail_loop

.Lnextk:
    # Next k
    leaq    1(%r11), %r11
    jmp     .Linner

.Lscale:
    # Scale row i by alpha
    # Vector part
    movq    $0, %rbx

.Lscalevec:
    cmpq    %r12, %rbx
    jge     .Lscalescalar

    # Load B[i][j..j+3]
    vmovupd (%r8, %rbx, 8), %ymm3
    # Multiply by alpha (ymm0)
    vmulpd  %ymm0, %ymm3, %ymm3
    # Store
    vmovupd %ymm3, (%r8, %rbx, 8)

    leaq    4(%rbx), %rbx
    jmp     .Lscalevec

.Lscalescalar:
    movq    %r12, %rbx

.Lscalescalar_loop:
    cmpq    %rsi, %rbx
    jge     .Lnexti

    vmovsd  (%r8, %rbx, 8), %xmm3
    vmulsd  %ymm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)

    leaq    1(%rbx), %rbx
    jmp     .Lscalescalar_loop

.Lnexti:
    leaq    1(%r9), %r9
    cmpq    %rdi, %r9
    jl      .Louter

    # Done
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
