    .file   "gemver.S"
    .text
    .globl  gemver
    .type   gemver, @function

    # Registers (System V AMD64):
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = A (double*)
    # rcx = u1 (const double*)
    # r8  = v1 (const double*)
    # r9  = u2 (const double*)
    # [rsp+8]  = v2 (const double*)
    # [rsp+16] = w (double*)
    # [rsp+24] = x (double*)
    # [rsp+32] = y (const double*)
    # [rsp+40] = z (const double*)

gemver:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %r11
    push    %r10

    # Save caller's r12-r15? We're using r12-r15 as local regs, we pushed r15, r14, r13, r12.
    # Actually let's be careful. Let me re-plan register usage.

    # Let me redo the register assignment:
    # Input:
    #   n       -> %rdi
    #   alpha   -> %xmm0
    #   beta    -> %xmm1
    #   A       -> %rdx
    #   u1      -> %rcx
    #   v1      -> %r8
    #   u2      -> %r9
    #   v2      -> [%rsp+8+48] after pushes... let me compute.
    
    # After 8 pushes (rbp, r15, r14, r13, r12, rbx, r11, r10), stack is 64 bytes down from original.
    # Original stack layout (from caller's perspective, at entry to gemver):
    #   [%rsp+0]  = return address? No, in leaf-less function, the caller already pushed return addr.
    #   Actually, at function entry (before our pushes):
    #   [%rsp+0]  = v2      (8th argument)
    #   [%rsp+8]  = w       (9th argument)
    #   [%rsp+16] = x       (10th argument)
    #   [%rsp+24] = y       (11th argument)
    #   [%rsp+32] = z       (12th argument)
    
    # After our 8 pushes, the saved args are at:
    #   [%rsp+64] = v2
    #   [%rsp+72] = w
    #   [%rsp+80] = x
    #   [%rsp+88] = y
    #   [%rsp+96] = z

    # Let me set up locals:
    # r12 = n
    # r13 = A (base)
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r10 = v2
    # r11 = w
    # rbp = x  (using rbp even though it's saved; it's fine)
    # rcx = y
    # r8  = z
    # r9  = ? free for loop counters / temporaries
    # rdx = ? free
    
    mov     %rdi, %r12        # r12 = n
    mov     %rdx, %r13        # r13 = A
    mov     %rcx, %r14        # r14 = u1
    mov     %r8,  %r15        # r15 = v1
    mov     %r9,  %rbx        # rbx = u2
    mov     8(%rsp), %r10     # r10 = v2  -- wait, after pushes, the args shifted
    # After 8 pushes, original [%rsp+0] is now at [%rsp+64]
    mov     64(%rsp), %r10    # r10 = v2
    mov     72(%rsp), %r11    # r11 = w
    mov     80(%rsp), %rbp    # rbp = x
    mov     88(%rsp), %rcx    # rcx = y
    mov     96(%rsp), %r8     # r8 = z

    # %xmm0 = alpha, %xmm1 = beta are preserved in registers? 
    # No, we used rdx, rcx, r8, r9 for other things. Let's reload alpha and beta.
    # Actually, alpha was in xmm0, beta in xmm1. We haven't clobbered them yet.
    # But we've moved things around. Let me save them.
    # Actually, I need to be more careful. Let me re-save.

    # Save alpha and beta to memory or registers we won't clobber.
    # Let's save alpha to a stack slot or use another xmm reg.
    # I'll save alpha and beta to local stack slots.
    # Actually, let me just keep them in xmm0 and xmm1 and be careful not to clobber.
    # But I'll need more xmm registers. Let me save alpha and beta.

    # Let me restructure: save alpha to [%rsp - 16] and beta to [%rsp - 8]
    # But we need stack space. Let me allocate some.

    # Actually, let me just save them in registers that are callee-saved or use stack.
    # xmm0 and xmm1 are caller-saved, so I need to preserve them if I want to use them later.
    # Let me save them to stack.

    movsd   %xmm0, -8(%rsp)    # save alpha
    movsd   %xmm1, -16(%rsp)   # save beta
    # Wait, -8(%rsp) and -16(%rsp) might overlap with saved registers.
    # After 8 pushes, [%rsp] is 64 bytes below original. The saved regs are at [%rsp] to [%rsp+63].
    # So [%rsp-8] and [%rsp-16] are above the pushed frame, which is in our function's frame. Should be fine.

    # Let me use dedicated slots. Let me just do:
    # Actually, let me reconsider. I'll save alpha and beta at specific offsets.
    # Let's define:
    #   alpha_loc = -24(%rsp)
    #   beta_loc  = -32(%rsp)
    # These are below the saved registers, in our local frame.

    movsd   %xmm0, -24(%rsp)
    movsd   %xmm1, -32(%rsp)

    # Now, Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] for all i,j
    # n is in r12
    cmp     $1, %r12
    jle     .Ldone1    # if n < 1, skip (but n >= 1 per spec)

.Lloop1:
    # For each row i:
    mov     %r12, %r9         # i = n (we'll count down)
    mov     $0, %rax          # i = 0

.Lrow1:
    # Load u1[i] and u2[i]
    movsd   (%r14, %rax, 8), %xmm2   # u1[i]
    movsd   (%rbx, %rax, 8), %xmm3   # u2[i]

    # For each column j:
    mov     $0, %rdx          # j = 0

.Lcol1:
    # A[i][j] is at A + (i*n + j)*8 = A + i*n*8 + j*8
    # Let's compute: A + (rax*r12 + rdx)*8
    # Use lea or just compute with imul

    # Load v1[j] and v2[j]
    movsd   (%r15, %rdx, 8), %xmm4   # v1[j]
    movsd   (%r10, %rdx, 8), %xmm5   # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    # tmp = u1[i]*v1[j]
    mulsd   %xmm4, %xmm2        # xmm2 = u1[i] * v1[j]
    # tmp2 = u2[i]*v2[j]
    mulsd   %xmm5, %xmm3        # xmm3 = u2[i] * v2[j]
    # sum = tmp + tmp2
    addsd   %xmm3, %xmm2        # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i][j] += sum
    # Address: r13 + (rax * r12 + rdx) * 8
    # Let's compute: mov %rax, %rsi; imul %r12, %rsi; add %rdx, %rsi; lea (%r13, %rsi, 8), %r11
    mov     %rax, %rsi
    imul    %r12, %rsi
    add     %rdx, %rsi
    lea     (%r13, %rsi, 8), %r11

    movsd   (%r11), %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm6, (%r11)

    inc     %rdx
    cmp     %r12, %rdx
    jl      .Lcol1

    inc     %rax
    cmp     %r12, %rax
    jl      .Lrow1

.Ldone1:
    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j] for all i
    # Load beta
    movsd   -32(%rsp), %xmm1   # beta

    # For each i:
    mov     $0, %rax           # i = 0

.Lrow2:
    # sum = 0
    xorpd   %xmm2, %xmm2       # sum = 0.0

    # For each j:
    mov     $0, %rdx           # j = 0

.Lcol2:
    # A[j][i] is at A + (j*n + i)*8
    mov     %rdx, %rsi
    imul    %r12, %rsi
    add     %rax, %rsi
    lea     (%r13, %rsi, 8), %r11

    movsd   (%r11), %xmm3       # A[j][i]
    movsd   (%rcx, %rdx, 8), %xmm4   # y[j]
    mulsd   %xmm4, %xmm3        # A[j][i] * y[j]
    addsd   %xmm3, %xmm2        # sum += A[j][i] * y[j]

    inc     %rdx
    cmp     %r12, %rdx
    jl      .Lcol2

    # x[i] += beta * sum
    mulsd   %xmm1, %xmm2        # beta * sum
    lea     (%rbp, %rax, 8), %r11
    movsd   (%r11), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    inc     %rax
    cmp     %r12, %rax
    jl      .Lrow2

    # Phase 3: x[i] += z[i] for all i
    mov     $0, %rax

.Lrow3:
    lea     (%rbp, %rax, 8), %r11
    lea     (%r8,  %rax, 8), %r14  # careful, r14 is u1. Let me use a different reg.
    # Let me use r9 for z address
    lea     (%r8,  %rax, 8), %r9
    movsd   (%r9), %xmm2
    movsd   (%r11), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    inc     %rax
    cmp     %r12, %rax
    jl      .Lrow3

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j] for all i
    # Load alpha
    movsd   -24(%rsp), %xmm1   # alpha

    mov     $0, %rax           # i = 0

.Lrow4:
    # sum = 0
    xorpd   %xmm2, %xmm2       # sum = 0.0

    # For each j:
    mov     $0, %rdx           # j = 0

.Lcol4:
    # A[i][j] is at A + (i*n + j)*8
    mov     %rax, %rsi
    imul    %r12, %rsi
    add     %rdx, %rsi
    lea     (%r13, %rsi, 8), %r11

    movsd   (%r11), %xmm3       # A[i][j]
    lea     (%rbp, %rdx, 8), %r14  # x[j] address, using r14 temporarily (overwriting u1 which is no longer needed)
    movsd   (%r14), %xmm4       # x[j]
    mulsd   %xmm4, %xmm3        # A[i][j] * x[j]
    addsd   %xmm3, %xmm2        # sum += A[i][j] * x[j]

    inc     %rdx
    cmp     %r12, %rdx
    jl      .Lcol4

    # w[i] += alpha * sum
    mulsd   %xmm1, %xmm2        # alpha * sum
    lea     (%r11, 0), %r11
    # Wait, r11 was used for A address. Let me compute w[i] address.
    lea     (%r10, %rax, 8), %r11   # w[i] address (r10 was v2, no longer needed)
    movsd   (%r11), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    inc     %rax
    cmp     %r12, %rax
    jl      .Lrow4

    # Epilogue
    pop     %r10
    pop     %r11
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .size   gemver, .-gemver
    .ident  "GCC: (x86_64)"
