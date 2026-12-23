    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # System V: rdi = n, rsi = q, rdx = flat
    # Save callee-saved registers if needed. We'll use xmm0-xmm15, and 
    # the caller saves xmm0-xmm7, so we must save xmm8-xmm15 if we use them.
    # Actually, in x86-64, the caller saves xmm0-xmm7, callee saves xmm8-xmm15.
    # So if we use xmm8 and above, we must save/restore them.
    # Alternatively, we can stick to xmm0-xmm7.

    # Let's use only xmm0-xmm7 to avoid save/restore.
    # We need several temporary doubles. Let's see how many we need at once.

    # For each iteration:
    #   Load p[i-1], p[i+1], p[i-2], p[i+2], u[i], u[i+1], gamma[i]
    #   That's 7 values. Plus intermediate results.
    #   We can reload as needed.

    movq    %rdi, %rcx          # rcx = n
    movq    %rsi, %r10          # r10 = q
    movq    %rdx, %r11          # r11 = flat
    xorl    %eax, %eax          # rax = i = 0

    # Preload constants into xmm registers (these persist across iterations)
    # We need: 1e-99, 0.85, 0.10, 0.75, 0.50, 1.0, 0.0, and abs mask
    # Let's store them in memory or reload each time. Reloading is fine for simplicity.
    # Actually, let's put them in a data section for efficiency.

    # For now, I'll reload constants each iteration. It's a bit wasteful but correct.

.loop:
    cmpq    %rcx, %rax
    jge     .done

    # rdx = q + 7*i
    movq    %rax, %rdx
    imulq   $7, %rdx
    addq    %r10, %rdx

    # Load p[i-1] at offset 11
    movsd   11(%rdx), %xmm0
    # Load p[i+1] at offset 25
    movsd   25(%rdx), %xmm1
    # d1 = |p[i+1] - p[i-1]|
    subsd   %xmm0, %xmm1
    # Abs: use a mask. Load mask and and.
    # Mask: 0x3FFFFFFFFFFFFFFF (all bits 1 except sign bit 63)
    # Let's load this from a data section, or use a trick.
    # Trick: subtract sign bit from sign bit? Or just load from memory.
    # For simplicity, I'll use a data section.

    # Let me define the mask in data section.
    # Actually, I can compute abs as: x - 2*signbit*signbit, but that's complex.
    # Easiest: and with mask. Let me put the mask in a .data section.

    # I'll need to restructure. Let me add a data section.

    # For now, let me use a different approach for abs:
    # If x < 0, then -x, else x.
    # cmpsd %xmm1, %xmm2  (0.0)
    # jge .positive
    # negsd %xmm1, %xmm1
    .positive:

    # This is getting complex. Let me just use the andpd approach with a loaded mask.
    # I'll define the mask in a data section.

    # Actually, let me just use the conditional approach for abs since we only do it a few times.
    
    # d1 = |p[i+1] - p[i-1]|
    # Already have p[i+1]-p[i-1] in xmm1
    movsd   $0.0, %xmm2
    cmpsd   %xmm2, %xmm1
    jge     .d1_pos
    negsd   %xmm1, %xmm1
.d1_pos:
    # Now xmm1 = d1

    # Load p[i-2] at offset 4
    movsd   4(%rdx), %xmm2
    # Load p[i+2] at offset 32
    movsd   32(%rdx), %xmm3
    # d2 = |p[i+2] - p[i-2]|
    subsd   %xmm2, %xmm3
    movsd   $0.0, %xmm4
    cmpsd   %xmm4, %xmm3
    jge     .d2_pos
    negsd   %xmm3, %xmm3
.d2_pos:
    # Now xmm3 = d2

    # denom = max(d2, 1e-99)
    movsd   $1e-99, %xmm4
    maxsd   %xmm4, %xmm3    # xmm3 = max(d2, 1e-99)

    # b = d1 / denom
    # d1 in xmm1, denom in xmm3
    divsd   %xmm3, %xmm1    # xmm1 = b

    # Load gamma[i] at offset 19
    movsd   19(%rdx), %xmm2
    # Load p[i] at offset 18
    movsd   18(%rdx), %xmm3
    # gamma_p = gamma[i] * p[i]
    mulsd   %xmm3, %xmm2    # xmm2 = gamma[i] * p[i]

    # z = d1 / (gamma[i] * p[i])
    # d1 in xmm1? No, we overwrote it. We need d1 again.
    # Let me recompute or save d1.

    # I need to save d1. Let me use a different register.
    # This is getting complex with limited xmm registers. Let me use memory for temporaries.
    
    # Actually, let me reconsider. I'll use the stack for temporaries if needed, or be smarter.
    # Let me reload d1's components if needed.
    
    # Actually, I'll just recompute d1 when needed, or save it.
    # For now, let me save d1 to the stack.
    
    # Push d1
    movapd  %xmm1, %xmm5    # Save b to xmm5 temporarily
    # Recompute d1
    movsd   11(%rdx), %xmm6
    movsd   25(%rdx), %xmm7
    subsd   %xmm6, %xmm7
    movsd   $0.0, %xmm0
    cmpsd   %xmm0, %xmm7
    jge     .d1_pos2
    negsd   %xmm7, %xmm7
.d1_pos2:
    # xmm7 = d1
    # z = d1 / (gamma * p)
    # gamma*p in xmm2, d1 in xmm7
    divsd   %xmm2, %xmm7    # xmm7 = z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    # b in xmm5
    movsd   $0.85, %xmm0
    subsd   %xmm5, %xmm0    # xmm0 = 0.85 - b
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm0    # xmm0 = (0.85-b)/0.10
    # min(1, xmm0)
    movsd   $1.0, %xmm3
    minsd   %xmm0, %xmm3    # xmm3 = min(1, ...)
    # max(0, xmm3)
    movsd   $0.0, %xmm2
    maxsd   %xmm3, %xmm2    # xmm2 = a

    # Load u[i] at offset 15
    movsd   15(%rdx), %xmm3
    # Load u[i+1] at offset 22
    movsd   22(%rdx), %xmm4
    # Compare u[i+1] < u[i]
    cmpsd   %xmm3, %xmm4
    jnl     .no_flow
    # f = max(a, min(1, (0.75 - z) / 0.50))
    # z in xmm7
    movsd   $0.75, %xmm0
    subsd   %xmm7, %xmm0    # xmm0 = 0.75 - z
    movsd   $0.50, %xmm3
    divsd   %xmm3, %xmm0    # xmm0 = (0.75-z)/0.50
    # min(1, xmm0)
    movsd   $1.0, %xmm4
    minsd   %xmm0, %xmm4    # xmm4 = min(1, ...)
    # max(a, xmm4), a in xmm2
    maxsd   %xmm4, %xmm2    # xmm2 = f
    jmp     .store_f
.no_flow:
    # f = 1.0
    movsd   $1.0, %xmm2

.store_f:
    # flat[i] = min(1, f)
    # f in xmm2
    movsd   $1.0, %xmm3
    minsd   %xmm2, %xmm3    # xmm3 = min(1, f)
    
    # Store to flat + 8*i
    movq    %rax, %rdx
    salq    $3, %rdx
    addq    %r11, %rdx
    movsd   %xmm3, (%rdx)

    incq    %rax
    jmp     .loop

.done:
    ret
    .size ni_flattening, .-ni_flattening
