.section .text
.globl gemver
.type gemver, @function

# Arguments:
# rdi: n (long)
# xmm0: alpha (double)
# xmm1: beta (double)
# rsi: A (double*)
# rdx: u1 (double*)
# rcx: v1 (const double*)
# r8: u2 (double*)
# r9: v2 (const double*)
# [rsp+8]: w (double*)
# [rsp+16]: x (double*)
# [rsp+24]: y (const double*)
# [rsp+32]: z (const double*)

# Callee saved regs to save: rbx, r12-r15, rbp
# We will use:
# rbx: n
# r12: A
# r13: u1
# r14: v1
# r15: u2
# r11: v2 (volatile, but safe to use if we don't clobber before we're done? 
#      Actually r11 is volatile. We can save it or use it carefully. 
#      Let's save r11 too? Or just use it since we control the stack?
#      Standard practice: save what you use. r11 is not callee-saved. 
#      But since we are writing a function, we should preserve callee-saved regs.
#      Volatile regs (rax, rcx, rdx, rsi, rdi, r8-r11) can be used freely.
#      We need pointers for: A, u1, v1, u2, v2, w, x, y, z.
#      That's 9 pointers + n.
#      Available GPRs: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
#      Callee saved: rbx, rbp, r12, r13, r14, r15.
#      
#      Let's assign:
#      rbx: n
#      r12: A
#      r13: u1
#      r14: v1
#      r15: u2
#      r11: v2 (volatile, but let's keep it in a callee-saved if possible? No, r11 is not callee-saved.
#           We must save r11 if we want to keep v2. Or use a callee-saved reg for v2.)
#      Let's use r10 for v2? No, r10 is also volatile.
#      We need to save: rbx, r12, r13, r14, r15.
#      We have 5 callee-saved GPRs (excluding rbp which we use for stack frame).
#      Pointers needed: A, u1, v1, u2, v2, w, x, y, z. (9 pointers).
#      Volatile GPRs: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11. (9 regs).
#      Perfect fit for volatile regs?
#      But we also need rbp for stack frame? Not necessarily. We can use rsp directly.
#      However, we need to access stack args [rsp+8] etc.
#      Let's map volatile regs to pointers:
#      rax: w
#      rcx: x
#      rdx: y
#      rsi: z (was A, need to move A to r12)
#      rdi: n (was n, need to move n to rbx)
#      r8: u2 (was u2)
#      r9: v2 (was v2)
#      r10: ?
#      r11: ?
#      
#      Wait, initial args:
#      rdi: n
#      rsi: A
#      rdx: u1
#      rcx: v1
#      r8: u2
#      r9: v2
#      
#      We need:
#      n -> rbx (save)
#      A -> r12 (save)
#      u1 -> r13 (save)
#      v1 -> r14 (save)
#      u2 -> r15 (save)
#      v2 -> r11 (volatile, but let's keep it here for now)
#      w -> rax (volatile)
#      x -> rcx (volatile, but rcx had v1. We moved v1 to r14. So rcx is free.)
#      y -> rdx (volatile, but rdx had u1. We moved u1 to r13. So rdx is free.)
#      z -> rsi (volatile, but rsi had A. We moved A to r12. So rsi is free.)
#      
#      So:
#      rdi -> rbx
#      rsi -> r12 (A)
#      rdx -> r13 (u1)
#      rcx -> r14 (v1)
#      r8 -> r15 (u2)
#      r9 -> r11 (v2)
#      [rsp+8] -> rax (w)
#      [rsp+16] -> rcx (x)
#      [rsp+24] -> rdx (y)
#      [rsp+32] -> rsi (z)
#
#      Callee-saved to save: rbx, r12, r13, r14, r15.
#      Volatile to use: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
#      We have plenty of XMM registers for data.

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Optional: push rbp if we use it, but we won't.
    
    # Move args to assigned registers
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = A
    movq    %rdx, %r13      # r13 = u1
    movq    %rcx, %r14      # r14 = v1
    movq    %r8,  %r15      # r15 = u2
    movq    %r9,  %r11      # r11 = v2
    
    movq    8(%rsp),  %rax  # rax = w
    movq    16(%rsp), %rcx  # rcx = x
    movq    24(%rsp), %rdx  # rdx = y
    movq    32(%rsp), %rsi  # rsi = z
    
    # xmm0 = alpha, xmm1 = beta are already in place.

    # ---------------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Outer loop i: 0 to n-1
    # ---------------------------------------------------------
    testq   %rbx, %rbx
    jz      .L_loop1_end

.L_loop1_i:
    # i is tracked by index. Let's use a counter in r8 (volatile) or r10?
    # We need to iterate i from 0 to n-1.
    # Let's use r10 as loop counter for i.
    movq    $0, %r10
.L_loop1_i_inner:
    cmpq    %r10, %rbx
    je      .L_loop1_end
    
    # Load u1[i] and u2[i]
    movsd   (%r13, %r10, 8), %xmm2  # u1[i]
    movsd   (%r15, %r10, 8), %xmm3  # u2[i]
    
    # Pointers for A row, v1, v2
    # A + i*n
    leaq    (%r12, %r10, 8), %r10   # Wrong, need n*n? No.
    # A is row-major. A[i*n + j].
    # r12 = A.
    # offset = i * n * 8? No, i*n elements.
    # Let's compute base pointer for row i.
    # We need a temp reg for A_row_ptr.
    # r10 is free? No, we used r10 as counter.
    # Let's use r9 as temp pointer? r9 is volatile.
    
    # Re-evaluate register usage for inner loop.
    # Counter: r10
    # A_row_ptr: r9
    # v1_ptr: r8
    # v2_ptr: r11 (but r11 holds v2 base. We need v2_ptr. We can use r11 directly if we advance it, but we need base for next i? No, v1 and v2 don't depend on i. So we can reset v1_ptr and v2_ptr to base each time? Or just iterate j from 0 to n for each i.
    # Yes, for each i, we process the whole row j=0..n-1.
    # So v1_ptr starts at v1 base (r14) every i iteration.
    # v2_ptr starts at v2 base (r11) every i iteration.
    # A_row_ptr starts at A + i*n*8.
    
    # Calculate A_row_ptr
    # r9 = r12 + r10 * rbx * 8
    # We don't have mul immediately.
    # imulq %rbx, %r10 -> r10 = i * n. 
    # But we need r10 for loop counter.
    # Let's use r8 for calculation?
    
    # Let's restructure.
    # Use r8 as A_row_ptr.
    # Use r10 as counter i.
    
    movq    %r10, %r8
    imulq   %rbx, %r8         # r8 = i * n
    leaq    (%r12, %r8, 8), %r8  # r8 = A + i*n*8
    
    # Initialize v1_ptr (r9?) and v2_ptr (r11 is base, let's use r9 for v2_ptr? No, r9 was for something else? 
    # Let's use r9 for v1_ptr and r10 is counter.
    # We need v2_ptr. Let's use r10? No, r10 is counter.
    # We have r11 (v2 base).
    # Let's use r9 for v1_ptr and r10 for counter.
    # Where do we put v2_ptr?
    # We can use r11 directly as a pointer that we reset? No, r11 is base.
    # Let's use r10 for counter, r8 for A_row, r9 for v1_ptr.
    # v2_ptr can be in r11? No, r11 is base.
    # Let's use r10 for counter.
    # r8: A_row_ptr
    # r9: v1_ptr
    # r11: v2_ptr (copy of base)
    
    movq    %r14, %r9         # v1_ptr = v1
    movq    %r11, %r11        # v2_ptr = v2 (r11 holds base, so we just use r11? No, we need to advance it. So we must copy it.)
    # Wait, r11 holds v2 base. If I advance r11, I lose base.
    # But v2 base is not needed for next i? No, v2 is used in every i loop for all j.
    # So for each i, we iterate j from 0 to n.
    # So we can just reload v2_ptr from base (r11) at start of i loop?
    # But r11 *is* the base.
    # So at start of i loop:
    #   r9 = r14 (v1 base)
    #   r10 = ? 
    #   We need a register for v2_ptr.
    #   Let's use r10 for v2_ptr? But r10 is counter.
    #   Let's use r8 for A_row, r9 for v1_ptr, r10 for counter i.
    #   v2_ptr: We can use r11? No, r11 is base.
    #   We need another GPR. r10 is counter.
    #   Let's use r8 for A_row.
    #   Let's use r9 for v1_ptr.
    #   Let's use r10 for v2_ptr? And use another reg for counter?
    #   We have rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    #   rax=w, rcx=x, rdx=y, rsi=z. (Don't clobber these if possible, or reload if we do).
    #   rdi is free.
    #   Let's use rdi for counter i.
    
    # Revised Loop 1 Registers:
    # rdi: i (counter)
    # r8: A_row_ptr
    # r9: v1_ptr
    # r10: v2_ptr
    # r11: v2_base (keep safe? r11 is volatile. We can save it to stack? 
    #        Or just copy r11 to r10 at start of i loop. r11 holds v2 base.
    #        So r10 = r11.
    
    # Let's restart Loop 1 with this setup.
    
    # We are at .L_loop1_i_inner
    # r10 was used previously? No, we are inside the block we just defined.
    # Let's clean up.
    
    # I will rewrite the code for Loop 1 cleanly.
    
    # ---------------------------------------------------------
    # Loop 1 Implementation
    # ---------------------------------------------------------
    testq   %rbx, %rbx
    jz      .L_loop1_done
    
    movq    $0, %rdi          # i = 0
.L_loop1_i_loop:
    cmpq    %rdi, %rbx
    je      .L_loop1_done
    
    # Setup pointers
    movq    %rdi, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8, 8), %r8   # r8 = A + i*n*8
    
    movq    %r14, %r9         # r9 = v1_ptr = v1_base
    movq    %r11, %r10        # r10 = v2_ptr = v2_base
    
    # Load scalars u1[i], u2[i]
    movsd   (%r13, %rdi, 8), %xmm2  # xmm2 = u1[i]
    movsd   (%r15, %rdi, 8), %xmm3  # xmm3 = u2[i]
    
    # Inner loop j: 0 to n-1
    # Vectorize j in chunks of 4
    movq    %rbx, %r11        # Use r11 as remaining j count? 
    # r11 holds v2_base. We need it? No, r10 holds v2_ptr.
    # But r11 is volatile. Can we use it? Yes.
    # But we need to be careful not to clobber r11 if we need base later?
    # We don't need v2_base again after this i loop? 
    # Wait, for next i, we reload r10 = r11.
    # So we must preserve r11 (v2_base) across i loops.
    # So we cannot use r11 for loop counter.
    # Let's use r11 for v2_base.
    # Use r10 for v2_ptr.
    # Use r9 for v1_ptr.
    # Use r8 for A_row_ptr.
    # Use rdi for i counter.
    # Use rbx for n.
    # We need a register for j counter or remaining count.
    # Let's use r11? No.
    # Let's use r10? No, r10 is v2_ptr.
    # Let's use r9? No, r9 is v1_ptr.
    # Let's use r8? No, r8 is A_row.
    # Let's use rax? rax is w. We don't use w until Loop 4.
    # But we might clobber it.
    # Let's save w to stack? No.
    # Let's use r11 for j counter? But we need v2_base in r11.
    # We can move v2_base to r15? No, r15 is u2_base.
    # We have r12-r15 saved.
    # r12=A, r13=u1, r14=v1, r15=u2.
    # v2_base is in r11 (volatile).
    # We can save v2_base to a callee-saved reg? We already used r12-r15.
    # We can save v2_base to stack?
    # Or just reload v2_ptr from [original_r11_value]?
    # Original r11 value is in memory? No, it was passed in r11.
    # We can store it to stack at prologue?
    # Or, since r11 is volatile, we can just assume we keep v2_base in r11 and not touch it?
    # But we need a register for j loop.
    # Let's use r10 for j loop? But r10 is v2_ptr.
    # We can advance v2_ptr (r10) and use it as the counter?
    # End of loop when r10 reaches v2_base + n*8.
    # We need v2_base + n*8.
    # Let's compute v2_end = r11 + rbx*8.
    
    # Let's do:
    # r10 = v2_ptr
    # v2_end = r11 + rbx*8
    
    leaq    (%r11, %rbx, 8), %r11  # r11 = v2_end (temporarily)
    # But we lost v2_base in r11.
    # We need v2_base for next i.
    # Let's save v2_base to r10? No.
    # Let's save v2_base to stack?
    # Or use r11 for v2_end, and reload v2_base from... where?
    # We can store v2_base to r15? No.
    # Let's push v2_base?
    # Actually, we can just use the fact that r11 originally held v2_base.
    # If we clobber r11, we lose it.
    # Let's save r11 to a stack slot at prologue?
    # Or use a different register.
    
    # Let's save v2_base to rbp? 
    # We didn't save rbp.
    # Let's just save v2_base to a local stack variable?
    # Or, simpler: 
    # The v2 array is `const double *v2`.
    # We can reload it if we save the pointer?
    # The pointer was in r11.
    # Let's move r11 to a callee-saved reg? 
    # We have r12-r15 used.
    # We can use rbp. Let's save/restore rbp?
    # It's easier to just save v2_base to the stack at the beginning.
    
    # Let's go back to prologue and add:
    # pushq %r11 ? No, r11 is volatile.
    # We'll just use r11 for v2_base and be careful.
    # For j loop, we can use a counter in r10?
    # But r10 is v2_ptr.
    # Let's use r9 for v1_ptr and r10 for v2_ptr.
    # And use r11 for j_end?
    # j_end = r11 + n*8?
    # We need v2_base to reset r10 for next i.
    # So we must keep v2_base.
    # Let's save v2_base to rbp.
    
    # I'll update the prologue to save rbp and use it for v2_base.
    # Actually, let's just save v2_base to the stack.
    # [rsp+40] is free?
    # Prologue pushed 5 regs (40 bytes).
    # Stack args were at [rsp+8..32] before push.
    # After push, they are at [rsp+48..72]?
    # This is getting messy.
    
    # Simplest: Use r11 for v2_base.
    # For j loop, use r10 for v2_ptr.
    # Compare r10 to v2_end.
    # v2_end = r11 + n*8.
    # We can compute v2_end into a temp reg?
    # We have rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # r8=A_row, r9=v1_ptr, r10=v2_ptr, r11=v2_base.
    # rdi=i_counter.
    # rbx=n.
    # r12-r15 saved.
    # rax=w, rcx=x, rdx=y, rsi=z.
    # We can use rax for v2_end?
    # Yes, we don't need w until Loop 4.
    
    # So:
    # rax = v2_end = r11 + rbx*8
    
    # Let's proceed.

    # We need to re-do the prologue to be safe?
    # No, I can just manage registers.
    
    # Back to Loop 1 inner.
    # r8 = A_row_ptr
    # r9 = v1_ptr
    # r10 = v2_ptr
    # r11 = v2_base
    # rdi = i
    # rbx = n
    # rax = v2_end
    
    movq    %r11, %rax
    leaq    (%rax, %rbx, 8), %rax  # rax = v2_end

    # Load u1[i], u2[i]
    movsd   (%r13, %rdi, 8), %xmm2
    movsd   (%r15, %rdi, 8), %xmm3

    # Vector loop j
    # Count = n
    # We can use rbx as count, but we need rbx for n later.
    # Let's use a counter for j.
    # We can iterate until r10 == rax.
    
.L_loop1_j_vec:
    cmpq    %r10, %rax
    jae     .L_loop1_j_scalar_done  # If r10 >= rax, done
    
    # Check if we have at least 4 elements left?
    # rax - r10 >= 32 bytes
    # movq %rax, %tmp; subq %r10, %tmp; cmpq $32, %tmp
    # If less, go to scalar.
    
    # Let's just do scalar for tail to keep it simple and correct.
    # Vector loop while r10 + 32 <= rax.
    
    movq    %rax, %r11        # Temporarily use r11? No, r11 is base.
    # Let's use r11 for temp? No.
    # Let's use rcx? rcx is x.
    # Let's use rdx? rdx is y.
    # Let's use rsi? rsi is z.
    # Let's use rax? rax is end.
    # Let's use r8? r8 is A_row.
    # Let's use r9? r9 is v1.
    # Let's use r10? r10 is v2.
    # Let's use rdi? rdi is i.
    # Let's use rbx? rbx is n.
    
    # We need a temp reg.
    # Let's save v2_base (r11) to stack?
    # Or just use r11 for temp and reload v2_base?
    # We can reload v2_base from... we don't have it saved elsewhere.
    # So we MUST preserve r11.
    
    # Let's use r11 for temp and save v2_base to [rsp-8]?
    # Stack alignment?
    # Let's just use scalar loop for j?
    # n can be large. Vectorization is important.
    
    # Let's save r11 to stack.
    # Stack is 16-byte aligned.
    # We can use [rsp-8] (red zone is 128 bytes, safe if no signals? 
    # Standard asm functions usually don't use red zone unless specified.
    # But System V allows 128 byte red zone for leaf functions.
    # This is not a leaf function? We don't call others.
    # So we can use red zone.
    
    # Actually, let's just use r11 for v2_end and save v2_base to rbp?
    # Let's save rbp and use it.
    
    # I will restart the implementation with a cleaner register plan.
    
    # Plan:
    # Save: rbx, r12-r15, rbp
    # Use rbp for v2_base.
    # r11 can be used for temp.
    
    # Prologue:
    # push rbp
    # mov rbp, rsp? No, we don't need frame.
    # Just save rbp.
    # move r11 to rbp.
    
    # This requires changing the prologue.
    # I will write the complete function now.

    # ---------------------------------------------------------
    # Full Implementation
    # ---------------------------------------------------------
    
    # I will rewrite the whole thing.

    # Arguments mapping:
    # rdi: n -> rbx
    # xmm0: alpha
    # xmm1: beta
    # rsi: A -> r12
    # rdx: u1 -> r13
    # rcx: v1 -> r14
    # r8: u2 -> r15
    # r9: v2 -> rbp (save rbp, then rbp = r9)
    # [rsp+8]: w -> rax
    # [rsp+16]: x -> rcx (old rcx was v1, now moved to r14)
    # [rsp+24]: y -> rdx (old rdx was u1, now moved to r13)
    # [rsp+32]: z -> rsi (old rsi was A, now moved to r12)
    
    # Callee saved: rbx, r12-r15, rbp.
    
    # Loop 1:
    # i loop: rdi
    # A_row: r8
    # v1_ptr: r9
    # v2_ptr: r10
    # v2_base: rbp
    # v2_end: r11 (temp)
    # u1_i: xmm2
    # u2_i: xmm3
    
    # Loop 2:
    # i loop (blocks of 4): rdi
    # acc_vec: xmm0? (alpha is in xmm0). Use xmm4-7?
    # x_ptr: rcx
    # A_ptr: r12
    # y_ptr: rdx
    
    # Loop 3:
    # i loop: rdi
    # x_ptr: rcx
    # z_ptr: rsi
    
    # Loop 4:
    # i loop: rdi
    # A_row: r8
    # x_ptr: rcx
    # w_ptr: rax
    # acc: xmm0? (alpha is in xmm0). Use xmm4.

    # Let's code it.

    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    
    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %r9,  %rbp     # v2_base = rbp
    
    # Stack args are now at [rsp+40], [rsp+48], [rsp+56], [rsp+64]
    movq    40(%rsp), %rax # w
    movq    48(%rsp), %rcx # x
    movq    56(%rsp), %rdx # y
    movq    64(%rsp), %rsi # z
    
    # ---------------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------
    testq   %rbx, %rbx
    jz      .L_loop1_done
    
    movq    $0, %rdi
.L_loop1_i_loop:
    cmpq    %rdi, %rbx
    je      .L_loop1_done
    
    # Setup pointers
    movq    %rdi, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8, 8), %r8   # r8 = A + i*n*8
    
    movq    %r14, %r9         # v1_ptr
    movq    %rbp, %r10        # v2_ptr
    
    # Load scalars
    movsd   (%r13, %rdi, 8), %xmm2  # u1[i]
    movsd   (%r15, %rdi, 8), %xmm3  # u2[i]
    
    # Compute v2_end
    movq    %rbp, %r11
    leaq    (%r11, %rbx, 8), %r11  # r11 = v2_end
    
    # Vector loop j
    # While r10 + 32 <= r11
    # We can do 4 at a time.
    
.L_loop1_j_vec:
    cmpq    %r10, %r11
    jae     .L_loop1_j_scalar
    
    # Check if remaining >= 32
    movq    %r11, %r11        # Temp
    subq    %r10, %r11
    cmpq    $32, %r11
    jb      .L_loop1_j_scalar
    
    # Load v1[4], v2[4]
    vmovupd (%r9), %ymm4
    vmovupd (%r10), %ymm5
    
    # Compute u1*v1 + u2*v2
    # ymm2 = u1[i], ymm3 = u2[i]
    # Need to broadcast u1[i], u2[i] to ymm?
    # Or use vshufpd to broadcast?
    # movsd gives 64-bit.
    # We can use vshufpd to duplicate low 64 to all lanes?
    # For AVX, we can broadcast from memory?
    # Or just multiply low 128 and high 128 separately?
    # Or use ymm2 with u1[i] in low 64, and broadcast?
    # vshufpd ymm2, ymm2, ymm2, 0x44 ? (0x44 = 01000100. b2=1, b0=1? No.
    # 0x44 = 0100 0100.
    # Lanes: 00, 00, 01, 01?
    # Let's just use two xmm ops or broadcast.
    # vmovddup? SSE2.
    # vmovddup ymm2, ymm2 ?
    # vmovddup duplicates the low 64-bit element to all 64-bit elements.
    # Yes.
    
    vmovddup (%r13, %rdi, 8), %ymm2  # u1[i] broadcast
    vmovddup (%r15, %rdi, 8), %ymm3  # u2[i] broadcast
    
    vmulpd  %ymm4, %ymm2, %ymm6  # u1*v1
    vmulpd  %ymm5, %ymm3, %ymm7  # u2*v2
    vaddpd  %ymm6, %ymm7, %ymm8  # sum
    
    # Load A[4], add, store
    vmovupd (%r8), %ymm9
    vaddpd  %ymm8, %ymm9, %ymm9
    vmovupd %ymm9, (%r8)
    
    # Advance pointers
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    
    jmp     .L_loop1_j_vec

.L_loop1_j_scalar:
    cmpq    %r10, %r11
    je      .L_loop1_i_next
    
    # Scalar tail
    vmovsd  (%r9), %xmm4
    vmovsd  (%r10), %xmm5
    vmulsd  (%r13, %rdi, 8), %xmm4  # u1[i]*v1[j]
    vmulsd  (%r15, %rdi, 8), %xmm5  # u2[i]*v2[j]
    vaddsd  %xmm4, %xmm5, %xmm6
    vmovsd  (%r8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r8)
    
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    jmp     .L_loop1_j_scalar

.L_loop1_i_next:
    incq    %rdi
    jmp     .L_loop1_i_loop

.L_loop1_done:
    # ---------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ---------------------------------------------------------
    # Vectorize i in blocks of 4.
    # Outer loop i: 0 to n-1.
    # If i+3 < n, vector.
    
    movq    $0, %rdi
.L_loop2_i_loop:
    cmpq    %rdi, %rbx
    je      .L_loop2_done
    
    # Check if we can do 4
    movq    %rdi, %r8
    addq    $3, %r8
    cmpq    %r8, %rbx
    jae     .L_loop2_i_scalar
    
    # Vector block for i, i+1, i+2, i+3
    # acc_vec = 0
    vpxor   %ymm4, %ymm4, %ymm4  # acc0
    vpxor   %ymm5, %ymm5, %ymm5  # acc1
    vpxor   %ymm6, %ymm6, %ymm6  # acc2
    vpxor   %ymm7, %ymm7, %ymm7  # acc3
    
    # We need to accumulate sum_j A[j][i] * y[j] for i..i+3.
    # A[j][i] is at A + j*n + i.
    # For fixed j, A[j][i..i+3] is contiguous.
    # So loop j from 0 to n-1.
    # Load y[j] (scalar).
    # Load A[j*n + i .. i+3] (ymm).
    # Multiply A_vec * y[j].
    # Add to acc_vecs?
    # Wait, acc is per i.
    # acc0 += A[j][i] * y[j]
    # acc1 += A[j][i+1] * y[j]
    # ...
    # So we need 4 scalar accumulators?
    # Or one ymm with 4 accs?
    # Yes, one ymm can hold 4 accs.
    # acc_ymm = [acc0, acc1, acc2, acc3]
    
    # Reset acc_ymm
    vpxor   %ymm4, %ymm4, %ymm4
    
    movq    $0, %r9         # j counter
.L_loop2_j_loop:
    cmpq    %r9, %rbx
    je      .L_loop2_j_done
    
    # Compute A_row_offset = r9 * n * 8
    movq    %r9, %r10
    imulq   %rbx, %r10
    leaq    (%r12, %r10, 8), %r10  # r10 = A + j*n*8
    
    # Add i offset
    leaq    (%r10, %rdi, 8), %r10  # r10 = A + j*n*8 + i*8
    
    # Load A[j][i..i+3]
    vmovupd (%r10), %ymm5
    
    # Load y[j]
    vmovsd  (%rdx, %r9, 8), %ymm6
    
    # Broadcast y[j] to ymm6
    vmovddup (%rdx, %r9, 8), %ymm6
    
    # Multiply
    vmulpd  %ymm5, %ymm6, %ymm7
    
    # Add to acc
    vaddpd  %ymm7, %ymm4, %ymm4
    
    incq    %r9
    jmp     .L_loop2_j_loop

.L_loop2_j_done:
    # Multiply acc by beta
    # xmm1 = beta
    vmulpd  %xmm1, %ymm4, %ymm5
    
    # Load x[i..i+3]
    vmovupd (%rcx, %rdi, 8), %ymm6
    
    # Add
    vaddpd  %ymm5, %ymm6, %ymm6
    
    # Store x
    vmovupd %ymm6, (%rcx, %rdi, 8)
    
    # Advance i by 4
    addq    $4, %rdi
    jmp     .L_loop2_i_loop

.L_loop2_i_scalar:
    # Scalar i
    # acc = 0
    vmovsd  (%rcx, %rdi, 8), %xmm4  # x[i]
    vpxor   %xmm5, %xmm5, %xmm5     # acc
    
    movq    $0, %r9         # j
.L_loop2_scalar_j:
    cmpq    %r9, %rbx
    je      .L_loop2_scalar_done
    
    movq    %r9, %r10
    imulq   %rbx, %r10
    leaq    (%r12, %r10, 8), %r10
    leaq    (%r10, %rdi, 8), %r10
    
    vmovsd  (%r10), %xmm6   # A[j][i]
    vmulsd  (%rdx, %r9, 8), %xmm6  # * y[j]
    vaddsd  %xmm6, %xmm5, %xmm5    # acc
    
    incq    %r9
    jmp     .L_loop2_scalar_j

.L_loop2_scalar_done:
    vmulsd  %xmm1, %xmm5, %xmm5   # beta * acc
    vaddsd  %xmm5, %xmm4, %xmm4   # x[i] + ...
    vmovsd  %xmm4, (%rcx, %rdi, 8)
    
    incq    %rdi
    jmp     .L_loop2_i_loop

.L_loop2_done:
    # ---------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ---------------------------------------------------------
    movq    $0, %rdi
.L_loop3_i_loop:
    cmpq    %rdi, %rbx
    je      .L_loop3_done
    
    movq    %rdi, %r8
    addq    $3, %r8
    cmpq    %r8, %rbx
    jae     .L_loop3_scalar
    
    vmovupd (%rcx, %rdi, 8), %ymm4
    vmovupd (%rsi, %rdi, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %rdi, 8)
    
    addq    $4, %rdi
    jmp     .L_loop3_i_loop

.L_loop3_scalar:
    vmovsd  (%rcx, %rdi, 8), %xmm4
    vaddsd  (%rsi, %rdi, 8), %xmm4
    vmovsd  %xmm4, (%rcx, %rdi, 8)
    
    incq    %rdi
    jmp     .L_loop3_i_loop

.L_loop3_done:
    # ---------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ---------------------------------------------------------
    movq    $0, %rdi
.L_loop4_i_loop:
    cmpq    %rdi, %rbx
    je      .L_loop4_done
    
    # Setup A_row
    movq    %rdi, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8, 8), %r8   # A_row
    
    # acc = 0
    vpxor   %xmm4, %xmm4, %xmm4
    
    movq    $0, %r9         # j
.L_loop4_j_loop:
    cmpq    %r9, %rbx
    je      .L_loop4_j_done
    
    # Check vector
    movq    %rbx, %r10
    subq    %r9, %r10
    cmpq    $4, %r10
    jb      .L_loop4_j_scalar
    
    # Load A[4], x[4]
    vmovupd (%r8, %r9, 8), %ymm5
    vmovupd (%rcx, %r9, 8), %ymm6
    
    vmulpd  %ymm5, %ymm6, %ymm7
    
    # Horizontal sum ymm7 to xmm4
    # ymm7 = [p0, p1, p2, p3]
    # vshufpd ymm7, ymm7, 0x11 -> [p1, p0, p3, p2]
    vshufpd $0x11, %ymm7, %ymm8
    vaddpd  %ymm7, %ymm8, %ymm8  # [p0+p1, p0+p1, p2+p3, p2+p3]
    
    # Extract high 128 and add to low 128?
    # vextractf128 or just use shuffle?
    # vshufpd ymm8, ymm8, 0x88?
    # Let's extract low and high 64?
    # Easier:
    # movd xmm_a, ymm8 (low 64)
    # vextracti128 xmm_b, ymm8, 1
    # movq xmm_c, xmm_b (low 64 of high 128, i.e., lane 2)
    # addsd xmm_a, xmm_c? No, we want sum of all 4.
    # ymm8 low 128 is [S0, S0]. High 128 is [S1, S1].
    # We want S0 + S1.
    # Let's just do:
    # vmovhlps?
    # Let's use scalar adds from ymm8.
    # vmovsd xmm9, ymm8 (p0+p1)
    # vextractf128 xmm10, ymm8, 1
    # vmovsd xmm11, xmm10 (p2+p3)
    # vaddsd xmm9, xmm11
    # vaddsd xmm4, xmm9
    
    vmovsd  %ymm8, %xmm9       # low 64 of ymm8 (S0)
    vextractf128 $1, %ymm8, %xmm10
    vmovsd  %xmm10, %xmm11     # low 64 of high 128 (S1)
    vaddsd  %xmm9, %xmm11, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4
    
    addq    $4, %r9
    jmp     .L_loop4_j_loop

.L_loop4_j_scalar:
    cmpq    %r9, %rbx
    je      .L_loop4_j_done
    
    vmovsd  (%r8, %r9, 8), %xmm5  # A[i][j]
    vmulsd  (%rcx, %r9, 8), %xmm5 # * x[j]
    vaddsd  %xmm5, %xmm4, %xmm4   # acc
    
    incq    %r9
    jmp     .L_loop4_j_scalar

.L_loop4_j_done:
    # w[i] += alpha * acc
    vmulsd  %xmm0, %xmm4, %xmm5   # alpha * acc
    vmovsd  (%rax, %rdi, 8), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax, %rdi, 8)
    
    incq    %rdi
    jmp     .L_loop4_i_loop

.L_loop4_done:
    # Epilogue
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
