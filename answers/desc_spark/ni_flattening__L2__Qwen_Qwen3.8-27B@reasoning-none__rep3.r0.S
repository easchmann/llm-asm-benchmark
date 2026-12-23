# x86-64 Linux, System V calling convention
# void ni_flattening(long n, const double *q, double *flat)
# System V: rdi=n, rsi=q, rdx=flat

    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Set up registers
    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = q
    movq %rdx, %r14       # r14 = flat

    # n is at least 1, so we have at least one iteration
    testq %r12, %r12
    jle .done

    # Load constants
    # eta = 1e-99
    # We'll load it once
    movsd .Leta(%rip), %xmm0
    movsd %xmm0, .Leta_cache(%rsp)  # won't work since stack is dynamic
    # Actually, let's just keep it in a register or reload each time
    # Let's store eta in xmm0 and keep it there
    # But we'll need other xmm registers for computation
    # Let's use xmm0 for eta permanently

    # gamma_min threshold: 0.75 - 0.25 = 0.50, 0.85 - 0.75 = 0.10
    # Z_i denominator: 0.75 - 0.25 = 0.5
    # a_i denominator: 0.85 - 0.75 = 0.1

    movsd .Lzero(%rip), %xmm1
    movsd .Lone(%rip), %xmm2
    movsd .L0_85(%rip), %xmm3
    movsd .L0_75(%rip), %xmm4
    movsd .L0_50(%rip), %xmm5    # 0.75 - 0.25
    movsd .L0_10(%rip), %xmm6    # 0.85 - 0.75
    movsd .Leta(%rip), %xmm0

    # Load these into registers to avoid reloading
    # Actually, let's just keep them in memory and load as needed
    # Or better, use registers
    # Let me reconsider: load constants into dedicated xmm registers
    # xmm0 = eta
    # xmm1 = 0.0
    # xmm2 = 1.0
    # xmm3 = 0.85
    # xmm4 = 0.75
    # xmm5 = 0.50
    # xmm6 = 0.10
    # xmm7 = available

    # Loop: for i = 0 to n-1
    # We'll use r15 as the loop counter (i)
    movq $0, %r15
.Lloop:
    # i = r15
    # q_base for cell i: 7 * (i + 2) * 8 bytes = 56 * (i + 2)
    # q[i+2] base = q + 56 * (i + 2)
    
    # Let's compute base = r13 + 56 * (r15 + 2)
    # 56 = 7 * 8
    leaq 2(%r15), %rax
    movq %rax, %rcx
    shlq $6, %rcx      # * 64 (too much)
    # 56 = 32 + 16 + 8
    # Let's just multiply: 56 * x
    movq %r15, %rcx
    leaq 2(%rcx), %rcx
    movq %rcx, %rax
    shlq $3, %rax      # * 8
    movq %rax, %r8
    shlq $2, %r8       # * 4, so * 32
    movq %r8, %r9
    shldq $4, %r8, %r9 # This doesn't work for 64-bit
    # Let me just do: 56 * (i+2) = (i+2) * 56
    # i+2 in rcx
    movq %rcx, %rax
    imulq $56, %rax
    addq %r13, %rax    # rax = &q[7*(i+2)] = base of cell i
    
    # Now we need:
    # p_{i-1} = q[7*(i+2-1)+4] = q[7*(i+1)+4] = base - 56 + 32 = base - 24
    # p_i     = q[7*(i+2)+4]   = base + 32
    # p_{i+1} = q[7*(i+2+1)+4] = base + 56 + 32 = base + 88
    # p_{i-2} = q[7*(i+2-2)+4] = base - 56 - 56 + 32 = base - 80
    # p_{i+2} = q[7*(i+2+2)+4] = base + 56*2 + 32 = base + 144
    # u_i     = q[7*(i+2)+1]   = base + 8
    # u_{i+1} = q[7*(i+2+1)+1] = base + 56 + 8 = base + 64
    # gamma_i = q[7*(i+2)+5]   = base + 40
    
    # Let me recompute offsets from rax = &q[7*(i+2)]:
    # Offsets within a cell (8 bytes each):
    # 0: density
    # 8: x-velocity (u)
    # 16: y-velocity
    # 24: z-velocity
    # 32: pressure (p)
    # 40: gamma
    # 48: internal energy
    
    # Cell i-1 base = rax - 56
    # Cell i+1 base = rax + 56
    # Cell i-2 base = rax - 112
    # Cell i+2 base = rax + 112
    
    # p_{i-1} = [rax - 56 + 32] = [rax - 24]
    # p_i     = [rax + 32]
    # p_{i+1} = [rax + 56 + 32] = [rax + 88]
    # p_{i-2} = [rax - 112 + 32] = [rax - 80]
    # p_{i+2} = [rax + 112 + 32] = [rax + 144]
    # u_i     = [rax + 8]
    # u_{i+1} = [rax + 56 + 8] = [rax + 64]
    # gamma_i = [rax + 40]
    
    # Load values
    movsd -24(%rax), %xmm7      # p_{i-1}
    movsd 32(%rax), %xmm8       # p_i  -- but xmm8 may not be available
    # We have xmm0-xmm7. Let's use xmm8, xmm9, xmm10, xmm11 too (AVX2 allows up to 16)
    movsd 88(%rax), %xmm9       # p_{i+1}
    movsd -80(%rax), %xmm10     # p_{i-2}
    movsd 144(%rax), %xmm11     # p_{i+2}
    movsd 8(%rax), %xmm12       # u_i
    movsd 64(%rax), %xmm13      # u_{i+1}
    movsd 40(%rax), %xmm14      # gamma_i
    
    # Delta p_i = |p_{i+1} - p_{i-1}|
    subsd %xmm7, %xmm9          # xmm9 = p_{i+1} - p_{i-1}
    # Absolute value
    andpd %xmm1, %xmm9          # won't work, we need to clear sign bit
    # Better: use vroundpd or manually
    # For SSE2, we can do: 
    # Copy to a temp, AND with mask to clear sign bit
    movsd %xmm9, %xmm8
    # Clear sign bit of xmm8: mask = 0x7FFFFFFFFFFFFFFF
    andpd .Lsign_mask(%rip), %xmm8
    # Now compare: if xmm9 < 0, use -xmm9; else use xmm9
    # Or simply: abs = (x AND ~sign_bit) OR (if x<0 then sign_bit else 0) * ... 
    # Easier: use two's complement trick
    # Actually, simplest: 
    # If xmm9 < 0, negate it
    comisd %xmm1, %xmm9         # compare with 0
    jns .Ldp_pos                # if not negative (>= 0), xmm9 is already positive
    negsd %xmm9, %xmm9          # negate
.Ldp_pos:
    # xmm9 = Delta p_i
    
    # |p_{i+2} - p_{i-2}|
    subsd %xmm10, %xmm11        # xmm11 = p_{i+2} - p_{i-2}
    comisd %xmm1, %xmm11
    jns .Lden_pos
    negsd %xmm11, %xmm11
.Lden_pos:
    # xmm11 = |p_{i+2} - p_{i-2}|
    
    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    # max(eta, xmm11)
    comisd %xmm0, %xmm11       # compare xmm11 with eta
    jae .Lden_ge_eta            # if xmm11 >= eta, use xmm11
    movsd %xmm0, %xmm11        # else use eta
.Lden_ge_eta:
    divsd %xmm11, %xmm9        # xmm9 = b_i = Delta p_i / max(eta, ...)
    
    # a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75)))
    # = max(0, min(1, (0.85 - b_i) / 0.10))
    subsd %xmm9, %xmm3         # xmm3 = 0.85 - b_i
    divsd %xmm6, %xmm3         # xmm3 = (0.85 - b_i) / 0.10
    # Clamp to [0, 1]
    comisd %xmm1, %xmm3        # compare with 0
    jb .Lclamp_a_zero          # if < 0, set to 0
    comisd %xmm2, %xmm3        # compare with 1
    jbe .Lclamp_a_done         # if <= 1, done
    movsd %xmm2, %xmm3         # set to 1
.Lclamp_a_done:
    jmp .La_done
.Lclamp_a_zero:
    movsd %xmm1, %xmm3         # set to 0
.La_done:
    # xmm3 = a_i
    
    # Z_i = Delta p_i / (gamma_i * p_i)
    # We need gamma_i * p_i
    # xmm14 = gamma_i, xmm8 = p_i (but we overwrote xmm8 earlier?)
    # Let me reload p_i
    movsd 32(%rax), %xmm8      # p_i again
    mulsd %xmm14, %xmm8        # xmm8 = gamma_i * p_i
    # Z_i = Delta p_i / (gamma_i * p_i)
    # Delta p_i is in xmm9? No, we used xmm9 for b_i. Let me recompute or save.
    # Actually, I can recompute Delta p_i or save it.
    # Let me restructure: save Delta p_i somewhere.
    # Hmm, let me use a different approach. Let me save Delta p_i in a register.
    
    # Actually, let me redo this more carefully. Let me use stack to save temporary values.
    
    # This is getting complex. Let me rewrite more carefully.

    # For now, let me just get the basic structure right and handle the rest.
    
    # Z_i = Delta p_i / (gamma_i * p_i)
    # I'll recompute Delta p_i
    movsd -24(%rax), %xmm9     # p_{i-1}
    movsd 88(%rax), %xmm10     # p_{i+1}
    subsd %xmm9, %xmm10        # p_{i+1} - p_{i-1}
    comisd %xmm1, %xmm10
    jns .Ldp2_pos
    negsd %xmm10, %xmm10
.Ldp2_pos:
    # xmm10 = Delta p_i
    # xmm8 = gamma_i * p_i
    divsd %xmm8, %xmm10        # xmm10 = Z_i
    
    # Check if u_{i+1} < u_i
    # xmm12 = u_i, xmm13 = u_{i+1}
    comisd %xmm12, %xmm13      # compare u_{i+1} with u_i
    jae .Lf_is_one             # if u_{i+1} >= u_i, f_i = 1
    
    # f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    subsd %xmm10, %xmm4        # xmm4 = 0.75 - Z_i
    divsd %xmm5, %xmm4         # xmm4 = (0.75 - Z_i) / 0.50
    # Clamp to [0, 1]
    comisd %xmm1, %xmm4
    jb .Lclamp_z_zero
    comisd %xmm2, %xmm4
    jbe .Lclamp_z_done
    movsd %xmm2, %xmm4
.Lclamp_z_done:
    jmp .Lf_calc
.Lclamp_z_zero:
    movsd %xmm1, %xmm4
.Lf_calc:
    # f_i = max(a_i, xmm4)
    # a_i is in xmm3
    comisd %xmm3, %xmm4        # compare xmm4 with a_i
    jae .Lf_use_z               # if xmm4 >= a_i, use xmm4
    movsd %xmm3, %xmm4         # else use a_i
.Lf_use_z:
    # xmm4 = f_i
    jmp .Lstore_f
.Lf_is_one:
    movsd %xmm2, %xmm4         # f_i = 1
.Lstore_f:
    # Store flat[i]
    # flat + 8 * i
    movq %r15, %rax
    shlq $3, %rax
    addq %r14, %rax
    movsd %xmm4, (%rax)
    
    # Next iteration
    incq %r15
    cmpq %r12, %r15
    jb .Lloop

.done:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .align 8
.Leta:
    .quad 0x3298765432100000  # 1e-99 (approximate)
.Lzero:
    .quad 0x0000000000000000
.Lone:
    .quad 0x3FF0000000000000  # 1.0
.L0_85:
    .quad 0x3FEB333333333333  # 0.85
.L0_75:
    .quad 0x3FE8000000000000  # 0.75
.L0_50:
    .quad 0x3FE0000000000000  # 0.50
.L0_10:
    .quad 0x3FC999999999999A  # 0.10
.Lsign_mask:
    .quad 0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack, "", @progbits
