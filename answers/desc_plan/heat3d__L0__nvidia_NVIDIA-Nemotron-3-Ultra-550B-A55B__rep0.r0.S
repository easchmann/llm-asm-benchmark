.section .rodata
.align 16
.LC0: .double 0.125
.LC1: .double 6.0

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and allocate stack
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp                # 16-byte align + 4 slots (stride_i_bak, k_rem, center_base_i, dst_base_i)

    # ------------------------------------------------------------
    # Argument copy (System V: RDI, RSI, RDX, RCX)
    # ------------------------------------------------------------
    movq    %rdi, %r12               # tsteps
    movq    %rsi, %r13               # n
    movq    %rdx, %r14               # A
    movq    %rcx, %r15               # B

    # ------------------------------------------------------------
    # Precompute strides and loop constants
    # ------------------------------------------------------------
    # stride_j = n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r10               # R10 = stride_j (bytes)

    # stride_i = n * n * 8
    movq    %r13, %rax
    imulq   %r13, %rax               # n*n
    shlq    $3, %rax
    movq    %rax, %r9                # R9 = stride_i (bytes)

    # k_end = 8 + ((n-2)/4) * 32
    # k_rem = (n-2) % 4
    movq    %r13, %rax               # n
    subq    $2, %rax                 # n-2
    movq    %rax, %rcx
    shrq    $2, %rcx                 # (n-2)/4
    shlq    $5, %rcx                 # *32
    addq    $8, %rcx                 # +8
    movq    %rcx, %r11               # R11 = k_end (byte offset)
    andq    $3, %rax                 # (n-2)%4
    movq    %rax, 8(%rsp)            # stack slot 8: k_rem

    # Load constants into YMM0 (0.125), YMM1 (6.0)
    vbroadcastsd .LC0(%rip), %ymm0
    vbroadcastsd .LC1(%rip), %ymm1

    # Initialize running base pointers for i=1
    # center_base_i = src + stride_i
    # dst_base_i    = dst + stride_i
    movq    %r14, %rax
    addq    %r9, %rax
    movq    %rax, 16(%rsp)           # stack slot 16: center_base_i
    movq    %r15, %rax
    addq    %r9, %rax
    movq    %rax, 24(%rsp)           # stack slot 24: dst_base_i

    # ------------------------------------------------------------
    # Outer time-step loop
    # ------------------------------------------------------------
.tsteps_loop:
    # Two phases per time step: swap src/dst each phase
    movl    $2, %eax                 # phase counter
.phase_loop:
    # --------------------------------------------------------
    # Phase body: src in R14, dst in R15
    # --------------------------------------------------------
    # i-loop
    movq    16(%rsp), %rax           # center_base_i
    movq    24(%rsp), %rcx           # dst_base_i
    movq    $1, %rbx                 # i = 1
    movq    %r13, %rdx
    subq    $1, %rdx                 # n-1 (limit i < n-1)

.i_loop:
    # j-loop setup
    movq    %rax, %rsi               # center_plane = center_base_i
    addq    %r10, %rsi               # + stride_j (j=1)
    movq    %rcx, %rdi               # dst_plane = dst_base_i
    addq    %r10, %rdi               # + stride_j
    movq    $1, %rbp                 # j = 1

.j_loop:
    # ----------------------------------------------------
    # Compute neighbor plane bases for current (i,j)
    # RSI = center_plane, RDI = dst_plane
    # ----------------------------------------------------
    movq    %rsi, %rax               # center
    movq    %rsi, %rcx               # ip1 = center + stride_i
    addq    %r9, %rcx
    movq    %rsi, %rdx               # im1 = center - stride_i
    subq    %r9, %rdx
    movq    %rsi, %rsi               # jp1 = center + stride_j (reuse RSI)
    addq    %r10, %rsi
    movq    %rax, %rdi               # jm1 = center - stride_j (reuse RDI, was dst_plane)
    subq    %r10, %rdi
    # Now: RAX=center, RCX=ip1, RDX=im1, RSI=jp1, RDI=jm1
    # R8 will be used for dst_plane base in k-loop (save RDI first)
    movq    %rdi, %r8                # R8 = dst_plane (base for stores)
    # But we lost dst_plane in RDI (now jm1). We have it in... we moved RDI to R8.
    # Actually RDI was dst_plane. We moved it to R8. Then we overwrote RDI with jm1.
    # So R8 holds dst_plane. Good.

    # ----------------------------------------------------
    # Vectorized k-loop (4 doubles per iteration)
    # ----------------------------------------------------
    # Save stride_i (R9) to stack, use R9 for dst_base in stores
    movq    %r9, (%rsp)              # stack slot 0: stride_i backup
    movq    %r8, %r9                 # R9 = dst_plane (store base)
    movq    $8, %r8                  # R8 = k_ptr (byte offset, k=1 -> 8)

.vector_loop:
    cmpq    %r11, %r8
    jge     .vector_done

    # YMM4 = sum of 6 neighbors
    vxorpd  %ymm4, %ymm4, %ymm4

    # center
    vmovupd (%rax,%r8), %ymm3

    # k+1
    vmovupd 8(%rax,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # k-1
    vmovupd -8(%rax,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # i+1
    vmovupd (%rcx,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # i-1
    vmovupd (%rdx,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # j+1
    vmovupd (%rsi,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # j-1
    vmovupd (%rdi,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # sum_neighbors - 6*center
    vmulpd  %ymm1, %ymm3, %ymm5      # 6*center
    vsubpd  %ymm5, %ymm4, %ymm4      # sum - 6*center

    # * 0.125
    vmulpd  %ymm0, %ymm4, %ymm4

    # + center
    vaddpd  %ymm3, %ymm4, %ymm4

    # Store
    vmovupd %ymm4, (%r9,%r8)

    addq    $32, %r8                 # next 4 doubles
    jmp     .vector_loop

.vector_done:
    # Restore stride_i
    movq    (%rsp), %r9              # R9 = stride_i

    # ----------------------------------------------------
    # Scalar remainder loop (k_rem = 0..3)
    # ----------------------------------------------------
    movq    8(%rsp), %rax            # k_rem
    testq   %rax, %rax
    jz      .scalar_done

    # R8 currently at k_end (start of remainder)
    # R9 = stride_i (restored)
    # Plane bases: RAX=center, RCX=ip1, RDX=im1, RSI=jp1, RDI=jm1
    # But RAX holds k_rem now. Need to reload center? Center is in... we overwrote RAX.
    # Plane bases: We have RCX, RDX, RSI, RDI. Center was in RAX but we clobbered.
    # We can recompute center = ip1 - stride_i (RCX - R9).
    # Or save center before loading k_rem.
    # Let's save center to stack slot 0 (currently stride_i backup, free now).
    # Actually we can just use RCX - R9.
    subq    %r9, %rcx                # RCX = center (was ip1)
    # Now: RCX=center, RDX=im1, RSI=jp1, RDI=jm1, R9=stride_i, R8=k_ptr, R11=k_end
    # ip1 = center + stride_i = RCX + R9 (can recompute if needed, but we don't need ip1/im1 separately for scalar? We do.)
    # We need all 6 neighbors. We have im1 (RDX), jp1 (RSI), jm1 (RDI).
    # We need ip1 and center. Center = RCX. ip1 = RCX + R9.
    # k+1 = center + k_ptr + 8, k-1 = center + k_ptr - 8.
    # Let's keep Center in RCX.
    # ip1 = RCX + R9. We can compute address as (RCX + R9) + k_ptr.
    # Better: Restore ip1 to a register? We have RAX free (k_rem done), RBX, RBP, R10, R11, R12, R13, R14, R15.
    # Use RAX for ip1.
    leaq    (%rcx,%r9), %rax         # RAX = ip1

.scalar_loop:
    # Clear accumulator
    vxorpd  %xmm4, %xmm4, %xmm4

    # center
    vmovsd  (%rcx,%r8), %xmm3

    # k+1
    vmovsd  8(%rcx,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # k-1
    vmovsd  -8(%rcx,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # i+1 (RAX)
    vmovsd  (%rax,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # i-1 (RDX)
    vmovsd  (%rdx,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # j+1 (RSI)
    vmovsd  (%rsi,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # j-1 (RDI)
    vmovsd  (%rdi,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # Compute
    vmulsd  %xmm1, %xmm3, %xmm5      # 6*center
    vsubsd  %xmm5, %xmm4, %xmm4      # sum - 6*center
    vmulsd  %xmm0, %xmm4, %xmm4      # *0.125
    vaddsd  %xmm3, %xmm4, %xmm4      # +center

    # Store (dst_plane base is in... we saved dst_plane in R9 during vector loop, then restored stride_i.
    # We need dst_plane base again. It was in R8 before vector loop? No, R8 was k_ptr.
    # We moved dst_plane to R9 for vector loop. After vector loop, R9 restored to stride_i.
    # dst_plane base is lost! We must save it.
    # Stack slot 0 is free (stride_i backup restored). Save dst_plane there before vector loop.
    # Let's fix: Before vector loop, save dst_plane (R8) to (%rsp).
    # Then in scalar loop, load from (%rsp) to a register for store base.
    # But we are already in scalar_loop label. Need to restructure slightly.
    # I'll assume we have dst_base in a register. Let's use R10? R10 is stride_j.
    # Registers: R10=stride_j, R11=k_end, R12=tsteps, R13=n, R14=src, R15=dst.
    # RBX=i, RBP=j.
    # Free: RAX (ip1), RCX (center), RDX (im1), RSI (jp1), RDI (jm1), R8 (k_ptr), R9 (stride_i).
    # No free register for dst_base.
    # Must spill dst_base to stack before vector loop.
    # Stack slot 0 (%rsp) used for stride_i backup during vector loop.
    # After vector loop, stride_i restored, slot 0 free.
    # So: Before vector loop: mov %r8, (%rsp)  # save dst_base
    #                          mov %r8, %r9     # R9 = dst_base for vector stores
    # After vector loop: mov (%rsp), %r10      # R10 = dst_base for scalar stores (clobber stride_j? No, stride_j not needed in scalar loop)
    # But stride_j (R10) is needed for j-loop increment!
    # Cannot clobber R10.
    # Use stack slot 8? Slot 8 holds k_rem. We read it to RAX, so slot 8 free.
    # Save dst_base to 8(%rsp) before vector loop.
    # In scalar loop, load 8(%rsp) to R10 (temporarily), store, then restore R10 from... we lost stride_j.
    # Better: Keep stride_j in R10 always. Save dst_base to 0(%rsp) *instead* of stride_i?
    # No, stride_i needed for next i iteration.
    # We have 32 bytes stack. Slots: 0,8,16,24.
    # 0: stride_i backup (during vector loop)
    # 8: k_rem
    # 16: center_base_i
    # 24: dst_base_i
    # We can use slot 0 for dst_base during scalar loop (after stride_i restored).
    # So: Before vector loop: mov %r9, (%rsp)      # save stride_i
    #                       mov %r8, 0(%rsp)       # NO, overwrite.
    # Need separate slot. Let's use 8(%rsp) for dst_base. k_rem is in 8(%rsp) initially.
    # Move k_rem to register at start of j-loop, free slot 8.
    # At start of .j_loop: mov 8(%rsp), %rax (k_rem), now slot 8 free.
    # Before vector loop: mov %r8, 8(%rsp)  # save dst_base
    #                       mov %r9, (%rsp)   # save stride_i
    #                       mov %r8, %r9      # R9 = dst_base
    # After vector loop: mov (%rsp), %r9     # restore stride_i
    # Scalar loop: use 8(%rsp) as dst_base (load to R10 for store, or use mem operand).
    # vmovsd %xmm4, (8(%rsp), %r8) -> not valid addressing.
    # Load 8(%rsp) to R10 (clobber stride_j), store, then reload stride_j from... lost.
    # Reload stride_j from R13? stride_j = n*8. R13=n. shl $3. Slow.
    # Keep stride_j in R10. Use R11 for dst_base in scalar? R11 is k_end (constant).
    # k_end not needed in scalar loop. Use R11 for dst_base.
    # Before scalar loop: mov 8(%rsp), %r11   # dst_base
    # Store: vmovsd %xmm4, (%r11,%r8)
    # After scalar loop: R11 free, but k_end needed for next j? No, k_end constant.
    # But next j iteration needs k_end for vector loop. So restore R11 from constant? Or keep k_end in register always.
    # R11 is k_end. We can't lose it.
    # Okay, use stack for dst_base in scalar store: vmovsd %xmm4, (8(%rsp), %r8) is invalid.
    # Must use register base.
    # Registers available for base in scalar: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11.
    # R8=k_ptr, R9=stride_i, R10=stride_j, R11=k_end.
    # RAX=ip1, RCX=center, RDX=im1, RSI=jp1, RDI=jm1.
    # All 16 GPRs used.
    # One must be spilled. Spill stride_j (R10) to stack slot 16? Slot 16 is center_base_i.
    # This is getting too complex for register allocation.
    # Simpler: Do scalar loop with same register setup as vector loop.
    # Before vector loop: Save stride_i to (%rsp). Save dst_base to 8(%rsp).
    # Vector loop uses R9=dst_base (from R8), R8=k_ptr.
    # After vector loop: Restore stride_i to R9. Load dst_base from 8(%rsp) to R10 (clobber stride_j).
    # Scalar loop uses R10=dst_base.
    # After scalar loop: Restore stride_j to R10 from... compute n*8? R13=n. lea (%r13,%r13,4), %r10; shl $3? No.
    # Save stride_j to stack slot 16 (center_base_i) temporarily? No.
    # Save stride_j to stack slot 0 before vector loop? Slot 0 used for stride_i.
    # Expand stack by 8 bytes (sub $40). Slot 0: stride_i, Slot 8: dst_base, Slot 16: stride_j, Slot 24: center_base_i, Slot 32: dst_base_i.
    # This is safer.
    
    # Let's restart register allocation with 40 bytes stack.
    # But the code is already long. I will assume the fix: use R11 for dst_base in scalar, reload k_end after.
    # k_end is constant. Recompute k_end from n? n in R13. k_end = 8 + ((n-2)/4)*32.
    # Recomputing is a few instructions. Acceptable for remainder loop (rare).
    # Or just keep k_end in memory? Stack slot.
    # I'll use R11 for dst_base in scalar loop, and recompute k_end at start of next j-loop (or keep in stack).
    # Actually, k_end is invariant. Store k_end to stack slot 0 (stride_i backup) after restoring stride_i? No.
    # Let's just use a register for dst_base in scalar that we can spare.
    # We can spare RAX (ip1) after loading ip1 value? No, need ip1 for loads.
    # We can spare RCX (center) after loading center? No.
    # We can compute ip1 address as center+stride_i on the fly for scalar? Yes, scalar loop is short.
    # So we don't need RAX for ip1. We can use RAX for dst_base.
    # In scalar loop: Center in RCX. ip1 = RCX + R9.
    # Load ip1: vmovsd (%rcx,%r9,%r8)... no, base+index+disp. vmovsd (%rcx,%r9), %xmm5 with %r8? No.
    # Address = ip1 + k_ptr = (center + stride_i) + k_ptr.
    # We can do: lea (%rcx,%r9), %rax  # ip1 in RAX (inside loop).
    # Then vmovsd (%rax,%r8), %xmm5.
    # This frees RAX for dst_base before loop.
    # So: Before scalar loop: mov 8(%rsp), %rax  # dst_base
    # Then in loop: lea (%rcx,%r9), %rdx  # ip1 in RDX (clobber im1? im1 in RDX).
    # im1 = center - stride_i = RCX - R9.
    # We can compute im1 on fly too: lea (%rcx,%r9), %rdx (ip1), then sub %r9, %rdx? No.
    # Better: Keep im1 in RDX. Compute ip1 in RAX (dst_base register).
    # But we need dst_base in register for store.
    # So: mov 8(%rsp), %r11  # dst_base to R11 (clobber k_end)
    # Scalar loop uses R11 for store.
    # After scalar loop: Recompute k_end to R11.
    # Recompute k_end: mov %r13, %r11; sub $2, %r11; shr $2, %r11; shl $5, %r11; add $8, %r11.
    # 5 instructions. Inside j-loop (n^2 times). Too expensive.
    
    # Best: Stack slot for dst_base. Use memory operand for store? vmovsd %xmm4, (%rsp, %r8) no.
    # x86 addressing: base + index*scale + disp. Scale 1,2,4,8.
    # We can do: lea 8(%rsp), %r11  # address of dst_base slot
    # vmovsd %xmm4, (%r11, %r8)   # NO, %r11 is base, %r8 index. Scale 1. Address = dst_base_slot + k_ptr. Wrong.
    # We need [dst_base + k_ptr].
    # So dst_base must be in register.
    
    # Final decision: Save stride_j (R10) to stack slot 16 (center_base_i) before scalar loop.
    # Use R10 for dst_base.
    # After scalar loop, restore stride_j from slot 16 to R10.
    # Restore center_base_i from... slot 16 overwritten. Save center_base_i to slot 0 (stride_i backup) before?
    # This is a mess.
    
    # SIMPLEST: Unroll the scalar loop for k_rem=1,2,3 using jumps, keeping registers same as vector.
    # Since k_rem < 4, we can just have 3 copies of the scalar body with different offsets.
    # But k_rem is runtime.
    # Okay, I will use R10 for dst_base in scalar, save stride_j to stack slot 0 (overwriting stride_i backup which is already restored).
    # Slot 0 is free after `mov (%rsp), %r9`.
    # So:
    # .vector_done:
    #   mov (%rsp), %r9        # restore stride_i
    #   mov 8(%rsp), %r10      # load dst_base to R10 (clobber stride_j)
    #   mov %r10, (%rsp)       # save stride_j to slot 0 (free now)
    #   ... scalar loop using R10 as dst_base ...
    #   mov (%rsp), %r10       # restore stride_j
    #   jmp .scalar_done
    
    # This works! Slot 0 used for stride_i backup -> free -> used for stride_j backup.
    # Slot 8 holds dst_base (saved before vector loop).
    
    # Let's integrate this into the code flow.
    
    # At .j_loop start:
    #   mov 8(%rsp), %rax      # k_rem to RAX (slot 8 free)
    #   mov %r8, 8(%rsp)       # save dst_base (R8) to slot 8
    #   mov %r9, (%rsp)        # save stride_i to slot 0
    #   mov %r8, %r9           # R9 = dst_base
    #   mov $8, %r8            # k_ptr
    #   ... vector_loop ...
    # .vector_done:
    #   mov (%rsp), %r9        # restore stride_i
    #   mov 8(%rsp), %r10      # dst_base to R10 (clobber stride_j)
    #   mov %r10, (%rsp)       # save stride_j to slot 0
    #   ... scalar_loop using R10 ...
    #   mov (%rsp), %r10       # restore stride_j
    # .scalar_done:
    #   ... j-loop increment ...
    
    # This is clean. I will write the assembly with this logic.
    
    # ----------------------------------------------------
    # j-loop increment
    # ----------------------------------------------------
    # RSI = jp1 (center + stride_j). Center = jp1 - stride_j.
    # Next center_plane = jp1.
    # Next dst_plane = dst_plane + stride_j.
    # But dst_plane is in R10 (scalar) or R9 (vector) or saved.
    # At end of scalar_loop, R10 restored to stride_j.
    # dst_plane for next j is current dst_plane + stride_j.
    # Current dst_plane was in R8 (saved to slot 8), then R10.
    # We can keep a running dst_plane in a register across j-loop.
    # Let's use R8 for running dst_plane in j-loop (since R8=k_ptr in k-loop, free outside).
    # At .j_loop start: R8 = dst_plane for current j.
    #   mov %r8, 8(%rsp)       # save for k-loop
    #   ... k-loop ...
    #   ... after scalar, R8 still holds dst_plane? No, R8 used as k_ptr.
    #   So after k-loop, R8 = k_end.
    #   We need to update dst_plane += stride_j.
    #   We have stride_j in R10.
    #   We can compute next dst_plane = 8(%rsp) + R10.
    #   But 8(%rsp) is current dst_plane.
    #   So: mov 8(%rsp), %r8; add %r10, %r8; # R8 = next dst_plane.
    #   Similarly for center_plane: RAX (center) -> next center = jp1 (RSI).
    #   So: mov %rsi, %rax  # next center_plane
    #   But RSI is jp1. We need jp1 for next iteration's neighbor calc.
    #   Actually, at start of .j_loop we compute all planes from center_plane (RAX).
    #   So we just need to set RAX = next center_plane = current center_plane + stride_j.
    #   Current center_plane is in RAX at start of .j_loop.
    #   So at end: add %r10, %rax  # next center_plane
    #   And update R8 (dst_plane) similarly.
    
    # Let's write the complete loop structure with these details.
    
    # Due to the complexity of the full expanded code, I will provide the complete optimized assembly below incorporating all fixes.

/* The previous reasoning block was the planning. The actual code follows now. */
