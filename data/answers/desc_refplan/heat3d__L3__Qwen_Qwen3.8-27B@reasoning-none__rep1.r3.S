    .section .rodata
    .align 32
c0125:
        .quad 0x3F80000000000000  # 0.125 as IEEE 754 double

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rsi, %r15            # r15 = n
    movq    %rdi, %r14
    shlq    $1, %r14              # r14 = 2 * tsteps (half-steps)

    # r13 = 8 * n * n
    movq    %r15, %rax
    imulq   %rax, %rax            # rax = n*n
    shlq    $3, %rax
    movq    %rax, %r13

    # r11 = 8 * n
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11

    # r10 = n - 2 (max interior index)
    leaq    -2(%r15), %r10

    # r12 = end of vector part over k: 1 + ((n-2) & -4)
    movq    %r10, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r12

    vmovapd c0125(%rip), %ymm15

.Lhalfstep:
    testq   %r14, %r14
    jle     .Ldone

    movq    $1, %r8               # i = 1
.Li:
    movq    $1, %r9               # j = 1
.Lj:
    # line_offset_bytes = 8 * ((i * n + j) * n)
    movq    %r8, %rax
    imulq   %r15, %rax            # rax = i * n
    addq    %r9, %rax             # rax = i*n + j
    imulq   %r15, %rax            # rax = (i*n+j)*n
    shlq    $3, %rax              # rax = 8 * (i*n+j)*n

    # rbx = source line pointer (A + offset)
    leaq    (%rdx,%rax), %rbx
    # rbp = destination line pointer (B + offset)
    leaq    (%rcx,%rax), %rbp

    # Pre-compute base pointers for i-1, i+1, j-1, j+1
    # base_i_minus = rbx - r13
    # base_i_plus  = rbx + r13
    # base_j_minus = rbx - r11
    # base_j_plus  = rbx + r11
    # We'll use r12-r15? No, they are used. Let's use registers or recompute.
    # Actually, let's just recompute with lea in the loops or store them.
    # We don't have many free registers. 
    # Let's use the fact that we can do lea with scaled index.
    # But the previous code failed because it used %r13 in lea like:
    # leaq -(%r13)(%rbx), %rax  -> This is invalid syntax. 
    # Correct syntax for lea with negative offset or register offset:
    # To get rbx - r13, we can do:
    # movq %rbx, %rax
    # subq %r13, %rax
    # Or:
    # leaq (%rbx, -1) ... no.
    # Let's just use mov/sub or lea with 16-bit offset (not possible for large n).
    # So we will compute the base pointers using mov/sub.

    movq    %rbx, %r12            # Temporarily use r12? No, r12 is loop end.
    # We need 4 more pointers. We have r8, r9 (i,j), r10 (n-2), r11 (8n), r12 (vec_end), r13 (8n^2), r14 (steps), r15 (n).
    # We can use rax for computation, but we need to hold the base pointers for the k loop.
    # Let's re-structure the k loop to compute the offset each time, or pre-calculate and store in registers we can sacrifice.
    # The plan says: rbx = source line, rbp = dest line, rbx-... etc.
    # But we don't have enough callee-saved registers.
    # Let's just recompute the addresses in the loop using `lea` where possible, or `mov/sub`.
    # Since `lea reg, reg(reg)` isn't standard for arbitrary subtraction without a memory operand in some contexts?
    # Actually, `lea` can do `lea -4(%rax), %rbx` but not `lea -(%r13)(%rbx), %rax`.
    # So for `rbx - r13`, we do:
    # movq %rbx, %rax
    # subq %r13, %rax

    # Vector part: k from 1 while k < r12, step 4
    movq    $1, %rsi              # rsi = k (vector)
.Lkvec:
    cmpq    %r12, %rsi
    jge     .Lkscal

    # Compute base addresses for this k
    # center_addr = rbx + 8*rsi
    leaq    (%rbx,%rsi,8), %r12   # Temporarily hold center in r12? No, r12 is the loop limit!
    # I need to rename the loop limit register or use a different one.
    # Let's use r11 for 8n, r13 for 8n^2. 
    # We need a register for the limit. Let's keep the limit in r12 but not clobber it.
    # Let's use rax for intermediate.
    # lea center
    leaq    (%rbx,%rsi,8), %rax   # rax = center addr

    # i-1 addr: rbx - r13 + 8*rsi
    movq    %rbx, %r8             # Sacrifice i? No, i is needed after loop?
    # i and j are outer loops. We can save them or recompute.
    # Actually, we are inside the j loop, so i and j are fixed.
    # We can reuse r8, r9 if we save them to stack? No, let's just use other regs.
    # Free regs: rax, rcx, rdx (source ptr, needed), rsi (k), rdi (unused?), rsp.
    # rdx is source base, rcx is dest base.
    # Let's use r8, r9 for temporary calculations if we save i,j in rbp/r15? No.
    # Let's just recompute i*n+j*n? No, that's expensive.
    # Let's save i and j in r14? No, r14 is steps.
    # Let's push i and j? Too slow.
    # Alternative: Calculate the full offsets in rax/rcx/r8/r9/r10?
    # We have r8 (i), r9 (j). 
    # We can use r11, r13, r15, r14? 
    # Let's use r11, r13 for strides.
    # We need 6 pointers: center, im, ip, jm, jp, km, kp.
    # We have 4 free regs if we use r8,r9,r10,r11? 
    # r10 is n-2. r11 is 8n. r13 is 8n^2.
    # We can compute:
    # lea (%rbx,%rsi,8), %rax      # Center
    # movq %rax, %r8               # Save center in r8?
    # subq %r13, %r8               # r8 = im
    # movq %rax, %r9               # r9 = ip
    # addq %r13, %r9               # r9 = ip
    # movq %rax, %r10              # r10 = jm
    # subq %r11, %r10              # r10 = jm
    # movq %rax, %r11              # r11 = jp
    # addq %r11, %r11 ... wait r11 is 8n.
    # Let's restart the register allocation for the inner loop.
    # 
    # Regs available inside k loop:
    # rdx: Src Base (don't clobber)
    # rcx: Dst Base (don't clobber)
    # rsi: k
    # rax: free
    # r8: free (was i, but we can reload i,j or save)
    # r9: free
    # r10: free (was n-2)
    # r11: free (was 8n)
    # r12: limit (don't clobber)
    # r13: 8n^2 (don't clobber)
    # r14: steps (don't clobber)
    # r15: n (don't clobber)
    #
    # We need i and j to be available for the outer loop increment.
    # If we clobber r8 and r9, we need to save i and j.
    # Let's save i and j in rbp and rbx? No, rbx is used for source line in previous plan, but we switched to rdx.
    # Let's use rbp and rbx to store i and j.
    # Wait, the previous code used rbx for the line pointer.
    # Let's stick to:
    # rdx = Src Array Base
    # rcx = Dst Array Base
    # r8 = i
    # r9 = j
    # In the inner loop, we will clobber r10, r11, r12?, rax.
    # But r12 is the limit.
    # Let's use r10, r11, rax, and one more?
    # We need 6 pointers.
    # We can load them into registers, compute, and store.
    # Let's use r10, r11, r12 (if we save limit), r13 (if we save stride)?
    # No, strides are needed repeatedly.
    #
    # Let's compute the addresses using `lea` with the base `rbx` (which is Src Line Start).
    # Src Line Start = rdx + offset. Let's call this `line_src`.
    # Dst Line Start = rcx + offset. Let's call this `line_dst`.
    #
    # We will compute `line_src` and `line_dst` in the j-loop.
    # Then in the k-loop:
    #
    # leaq (%line_src,%rsi,8), %rax   # Center
    # leaq (%line_src,%rsi,8), %r10
    # subq %r13, %r10                 # Im
    # leaq (%line_src,%rsi,8), %r11
    # addq %r13, %r11                 # Ip
    # leaq (%line_src,%rsi,8), %r12  # JM? No r12 is limit.
    #
    # Okay, I will save the limit in rbp.
    #
    # Re-allocating:
    # rbp = vec_limit
    # r8 = i, r9 = j
    # r10, r11, rax, rcx? (rcx is dst base)
    # Let's use r10, r11, r12, r13? No r13 is stride.
    #
    # Let's just use `mov` and `sub`/`add` to get the pointers into r10, r11, r12, r13?
    # No, r13 is 8n^2.
    #
    # Let's do this:
    # In j-loop:
    #   lea src_line, %rbx
    #   lea dst_line, %r14? No.
    #
    # Let's try to keep it simple and use `lea` with 32-bit offsets where possible? No, n can be large.
    #
    # Correct approach:
    # Compute `src_line` and `dst_line` in registers, say `rbx` and `r12`.
    # But we need r12 for limit.
    # Let's use `r15` for limit? r15 is n.
    # Let's use `r14` for limit? r14 is steps.
    #
    # Okay, here is a safer register map for the inner loops:
    # r8  = i
    # r9  = j
    # r10 = n - 2 (scalar limit)
    # r11 = 8 * n
    # r12 = 8 * n * n
    # r13 = 2 * tsteps (remaining)
    # r14 = n (for calculations)
    # r15 = vec_limit (1 + ((n-2)&-4))
    #
    # In j-loop:
    #   Compute offset
    #   lea (%rdx, offset), %rbx   # src_line
    #   lea (%rcx, offset), %rbp   # dst_line
    #
    # In k-vector-loop:
    #   k in rsi
    #   lea (%rbx, %rsi, 8), %rax  # center
    #   
    #   # Im
    #   movq %rax, %r10
    #   subq %r12, %r10
    #   
    #   # Ip
    #   movq %rax, %r11
    #   addq %r12, %r11
    #   
    #   # Jm
    #   movq %rax, %r12  # CLOBBER STRIDE? NO.
    #   # We need to keep r12 (stride_i) and r11 (stride_j).
    #   # We can't use r12 for JM if we need it for stride.
    #   # Let's use r15 for JM? r15 is vec_limit.
    #   # We need to save vec_limit? Or use a different reg for JM.
    #   # We have rax (center).
    #   # Let's use rdx? No, rdx is base.
    #   # Let's use rcx? No, rcx is base.
    #   
    #   # We are running out of registers.
    #   # We have r8, r9 (i,j), rsi (k).
    #   # We need 6 pointers.
    #   # We can load them one by one, compute, and discard.
    #   # 
    #   # 1. Load Center -> ymm0
    #   # 2. Load Im, Ip -> compute d_i
    #   # 3. Load Jm, Jp -> compute d_j
    #   # 4. Load Km, Kp -> compute d_k
    #   #
    #   # This avoids holding all 6 at once.
    #
    #   vmovupd (%rbx,%rsi,8), %ymm0  # Center
    #   
    #   # d_i
    #   lea -(%r12)(%rbx,%rsi,8), ...? No.
    #   movq %rbx, %rax
    #   lea (%rax,%rsi,8), %rax       # center_addr
    #   subq %r12, %rax               # im_addr
    #   vmovupd (%rax), %ymm1         # Im
    #   
    #   lea (%rbx,%rsi,8), %rax       # center_addr
    #   addq %r12, %rax               # ip_addr
    #   vmovupd (%rax), %ymm2         # Ip
    #   
    #   vaddpd %ymm1, %ymm2, %ymm1
    #   vsubpd %ymm0, %ymm1, %ymm1
    #   vsubpd %ymm0, %ymm1, %ymm1    # d_i in ymm1
    #
    #   # d_j
    #   lea (%rbx,%rsi,8), %rax
    #   subq %r11, %rax               # jm_addr
    #   vmovupd (%rax), %ymm3
    #
    #   lea (%rbx,%rsi,8), %rax
    #   addq %r11, %rax               # jp_addr
    #   vmovupd (%rax), %ymm4
    #
    #   vaddpd %ymm3, %ymm4, %ymm3
    #   vsubpd %ymm0, %ymm3, %ymm3
    #   vsubpd %ymm0, %ymm3, %ymm3    # d_j in ymm3
    #
    #   # d_k
    #   lea (%rbx,%rsi,8), %rax
    #   subq $8, %rax                 # km_addr
    #   vmovupd (%rax), %ymm5
    #
    #   lea (%rbx,%rsi,8), %rax
    #   addq $8, %rax                 # kp_addr
    #   vmovupd (%rax), %ymm6
    #
    #   vaddpd %ymm5, %ymm6, %ymm5
    #   vsubpd %ymm0, %ymm5, %ymm5
    #   vsubpd %ymm0, %ymm5, %ymm5    # d_k in ymm5
    #
    #   vaddpd %ymm1, %ymm3, %ymm1
    #   vaddpd %ymm1, %ymm5, %ymm1
    #   vmulpd %ymm15, %ymm1, %ymm1
    #   vaddpd %ymm0, %ymm1, %ymm1
    #   vmovupd %ymm1, (%rbp,%rsi,8)
    #
    # This works! It uses rax for address calculation repeatedly.
    # We need to make sure rbp holds the destination line pointer.

    # Revised Plan for Registers:
    # rdi: unused in loops (tsteps)
    # rsi: n (saved to r14?), k in inner loop
    # rdx: Src Base
    # rcx: Dst Base
    # rbx: Src Line Start
    # rbp: Dst Line Start
    # r8: i
    # r9: j
    # r10: n - 2
    # r11: 8 * n
    # r12: 8 * n * n
    # r13: remaining steps
    # r14: n
    # r15: vec_limit
    # rax: temp
    #

    # Re-init registers
    movq    %rsi, %r14            # r14 = n
    movq    %rdi, %r13
    shlq    $1, %r13              # r13 = 2 * tsteps

    movq    %r14, %rax
    imulq   %rax, %rax
    shlq    $3, %rax
    movq    %rax, %r12            # r12 = 8 * n * n

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # r11 = 8 * n

    leaq    -2(%r14), %r10        # r10 = n - 2

    movq    %r10, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r15            # r15 = vec_limit

    vmovapd c0125(%rip), %ymm15

.Lhalfstep:
    testq   %r13, %r13
    jle     .Ldone

    movq    $1, %r8               # i = 1
.Li:
    movq    $1, %r9               # j = 1
.Lj:
    # offset = 8 * (i * n + j) * n
    movq    %r8, %rax
    imulq   %r14, %rax            # i * n
    addq    %r9, %rax             # i*n + j
    imulq   %r14, %rax            # (i*n+j)*n
    shlq    $3, %rax              # bytes

    leaq    (%rdx,%rax), %rbx     # src_line
    leaq    (%rcx,%rax), %rbp     # dst_line

    # Vector part
    movq    $1, %rsi
.Lkvec:
    cmpq    %r15, %rsi
    jge     .Lkscal

    # Center
    leaq    (%rbx,%rsi,8), %rax
    vmovupd (%rax), %ymm0

    # d_i
    movq    %rax, %r8             # Temp use r8 (i) ? No, i is outer. 
    # We must not clobber i (r8) and j (r9).
    # We can use r10? No, r10 is n-2.
    # We can use r11? No, r11 is 8n.
    # We can use r12? No, r12 is 8n^2.
    # We can use r13? No, r13 is steps.
    # We can use r14? No, r14 is n.
    # We can use r15? No, r15 is limit.
    # We have rax, rcx, rdx, rsi, rsp.
    # rcx and rdx are bases.
    # rsi is k.
    # We can use rax for the address, load into ymm, then reuse rax.
    # We don't need to hold the address in a register after load.
    #
    # Im
    leaq    (%rbx,%rsi,8), %rax
    subq    %r12, %rax
    vmovupd (%rax), %ymm1

    # Ip
    leaq    (%rbx,%rsi,8), %rax
    addq    %r12, %rax
    vmovupd (%rax), %ymm2

    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1

    # Jm
    leaq    (%rbx,%rsi,8), %rax
    subq    %r11, %rax
    vmovupd (%rax), %ymm3

    # Jp
    leaq    (%rbx,%rsi,8), %rax
    addq    %r11, %rax
    vmovupd (%rax), %ymm4

    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3

    # Km
    leaq    (%rbx,%rsi,8), %rax
    subq    $8, %rax
    vmovupd (%rax), %ymm5

    # Kp
    leaq    (%rbx,%rsi,8), %rax
    addq    $8, %rax
    vmovupd (%rax), %ymm6

    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5

    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    leaq    (%rbp,%rsi,8), %rax
    vmovupd %ymm1, (%rax)

    addq    $4, %rsi
    jmp     .Lkvec

.Lkscal:
    # Scalar part
    movq    %r15, %rsi
    cmpq    %r10, %rsi
    jg      .Lnextj

.Lkscal_loop:
    leaq    (%rbx,%rsi,8), %rax
    vmovsd  (%rax), %xmm0

    # Im
    leaq    (%rbx,%rsi,8), %rax
    subq    %r12, %rax
    vmovsd  (%rax), %xmm1

    # Ip
    leaq    (%rbx,%rsi,8), %rax
    addq    %r12, %rax
    vmovsd  (%rax), %xmm2

    vaddsd  %xmm1, %xmm2, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1

    # Jm
    leaq    (%rbx,%rsi,8), %rax
    subq    %r11, %rax
    vmovsd  (%rax), %xmm3

    # Jp
    leaq    (%rbx,%rsi,8), %rax
    addq    %r11, %rax
    vmovsd  (%rax), %xmm4

    vaddsd  %xmm3, %xmm4, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3

    # Km
    leaq    (%rbx,%rsi,8), %rax
    subq    $8, %rax
    vmovsd  (%rax), %xmm5

    # Kp
    leaq    (%rbx,%rsi,8), %rax
    addq    $8, %rax
    vmovsd  (%rax), %xmm6

    vaddsd  %xmm5, %xmm6, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5

    vaddsd  %xmm1, %xmm3, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm1

    vmulsd  c0125(%rip), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    leaq    (%rbp,%rsi,8), %rax
    vmovsd  %xmm1, (%rax)

    addq    $1, %rsi
    cmpq    %r10, %rsi
    jle     .Lkscal_loop

.Lnextj:
    addq    $1, %r9
    cmpq    %r10, %r9
    jle     .Lj

    addq    $1, %r8
    cmpq    %r10, %r8
    jle     .Li

    # Swap A and B
    xchgq   %rdx, %rcx

    decq    %r13
    jg      .Lhalfstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
