    .globl jacobi1d
    .text
    .p2align 4

    .section .rodata
    .p2align 3
.L3f32:
    .long 0x40080000          # 3.0 as float bits for broadcast via psrlq trick? No, need double.
    # Actually, let's just store a double 3.0
    .section .rodata
    .p2align 3
.Ldouble3:
    .double 3.0               # 0x4008000000000000

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We do 2*tsteps half-steps.
    # rdi will hold the remaining half-steps count.
    shl rdi, 1                # rdi = 2 * tsteps
    
    mov r9, rsi
    dec r9                    # r9 = n - 1 (end of interior, exclusive)
    
    # Compute r8: end of vector part
    # i starts at 1, step 4, while i < r8 and i <= n-2-3 = n-5
    # r8 = 1 + ((n-2) & -4)
    # Let's compute: tmp = n - 2, then align down to multiple of 4, then + 1
    mov rax, rsi
    sub rax, 2                # rax = n - 2
    # align down to multiple of 4
    and rax, -4               # rax = ((n-2) & -4)
    add rax, 1                # rax = 1 + ((n-2) & -4) = r8
    mov r8, rax
    
    # Load 3.0 into ymm2
    movsd ymm2, .Ldouble3
    # Broadcast ymm2 to all 4 lanes? Actually, we want to divide by 3.0,
    # so we can use divpd. But we need 3.0 in all lanes.
    # Let's just use a movapd to load the double and then broadcast, or 
    # simply use a scalar value replicated.
    # Easier: load the double, then unpack to 2 doubles, then to 4?
    # Or just use movapd with a 32-byte constant.
    # Let's create a proper broadcast constant.
    
    .section .rodata
    .p2align 4
.L3vec:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0
    
    .text
    # Reload ymm2 with the 3.0 broadcast
    vmovapd ymm2, .L3vec
    
    # Main loop over half-steps
.Lhalf_step_loop:
    test rdi, rdi
    jle .Ldone
    
    # Vector part: i from 1 to r8-1 (exclusive), step 4
    mov rax, 1                # i = 1
    # Loop: while rax < r8
.Lvec_inner:
    cmp rax, r8
    jge .Lvec_done
    
    # Load src[i-1], src[i], src[i+1] vectors
    # Address for src + 8*(i-1) = rdx - 8
    # Address for src + 8*i = rdx
    # Address for src + 8*(i+1) = rdx + 8
    # But rdx is the base of src, and rax is i.
    # So:
    #   src + 8*(i-1) = rdx + 8*(rax-1)
    #   src + 8*i     = rdx + 8*rax
    #   src + 8*(i+1) = rdx + 8*(rax+1)
    
    # Let's use rax as the index, and compute offsets.
    # Since rax changes, we can use scaled index addressing.
    # But we need three loads with different offsets.
    
    # Let me use a different approach: 
    # For i, load:
    #   v0 = [rdx + 8*(i-1)]
    #   v1 = [rdx + 8*i]
    #   v2 = [rdx + 8*(i+1)]
    
    # Using rax as the current i:
    #   offset0 = 8*(i-1) = 8*i - 8
    #   offset1 = 8*i
    #   offset2 = 8*(i+1) = 8*i + 8
    
    # We can compute 8*i once.
    # Actually, let's just use lea and relative addressing.
    
    # For simplicity, let me use:
    #   lea r10, [rdx + rax*8 - 8]  # src[i-1..i+2]
    #   lea r11, [rdx + rax*8]      # src[i..i+3]
    #   lea r12, [rdx + rax*8 + 8]  # src[i+1..i+4]
    
    # But I'm using too many registers. Let me use the fact that
    # I can compute the base as rdx + 8*(i-1), and then load with +0, +8, +16.
    
    # Actually, the plan says:
    # load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    # addresses: src + 8*i - 8, src + 8*i, src + 8*i + 8
    
    # Let's compute base = rdx + 8*i - 8
    lea r10, [rdx + rax*8 - 8]
    vmovupd ymm0, [r10]          # src[i-1], src[i], src[i+1], src[i+2]
    vmovupd ymm1, [r10 + 8]      # src[i], src[i+1], src[i+2], src[i+3]
    vmovupd ymm3, [r10 + 16]     # src[i+1], src[i+2], src[i+3], src[i+4]
    
    # Now add them
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3
    vdivpd ymm0, ymm0, ymm2      # divide by 3.0
    
    # Store to dst[i-1..i+2]? No, to dst[i..i+3]
    # dst + 8*i = rdx? No, rcx is dst base.
    # dst + 8*i = rcx + 8*rax
    vmovupd [rcx + rax*8], ymm0
    
    add rax, 4
    jmp .Lvec_inner
.Lvec_done:
    
    # Scalar part: i from max(r8, 1) to n-2 (i.e., while rax < r9)
    # But rax was used for the vector loop, now it's >= r8.
    # If r8 > 1, rax = r8 or more.
    # We need to start from r8 if r8 >= 1, but actually we need i from 1 to n-2.
    # The vector loop covered i = 1, 5, 9, ... up to < r8.
    # The scalar loop should cover the remaining i values.
    # But the plan says: "Scalar part: i while i < n - 1"
    # This seems to imply the scalar loop handles ALL interior elements, which would be wrong.
    # Let me re-read the plan.
    
    # The plan says:
    # 1. Vector part: i from 1 while i < r8, step 4
    # 2. Scalar part: i while i < n - 1
    
    # This can't be right because they'd overlap. Let me re-interpret.
    # I think the plan means:
    # - Vector loop handles i = 1, 5, 9, ...
    # - Scalar loop handles the remaining i values (those not covered by vector)
    
    # But the plan says "Scalar part: i while i < n - 1", which would start from i=1 again.
    # That's a mistake in the plan. Let me fix it.
    
    # The scalar loop should start from where the vector loop left off, or handle the tail.
    # Actually, the vector loop covers i = 1, 5, 9, ..., up to the largest i < r8 where i ≡ 1 (mod 4).
    # The scalar loop should cover the remaining i values from 1 to n-2 that weren't covered.
    
    # Hmm, this is getting complicated. Let me think differently.
    # 
    # Actually, I think the intent is:
    # - The vector loop processes i = 1, 5, 9, ... as long as i < r8
    # - The scalar loop processes the remaining i values, which are:
    #   - i = 2, 3, 4 (if they exist and < n-1)
    #   - i = 6, 7, 8 (if they exist and < n-1)
    #   - etc.
    #
    # But that's not how you'd typically do it. Usually you'd do:
    # - Vector loop for the bulk
    # - Scalar loop for the tail
    #
    # But the plan says the scalar loop runs "while i < n-1", which suggests it runs from i=1 to n-2.
    # That would mean the vector loop and scalar loop overlap, which is wrong.
    #
    # Let me re-read the plan more carefully:
    # "Vector part: i from 1 while i < r8, step 4"
    # "Scalar part: i while i < n - 1"
    #
    # I think the plan has a bug. The scalar loop should only handle the elements NOT covered by the vector loop.
    #
    # Let me fix this: after the vector loop, rax = the first i >= r8 (i.e., rax = r8 or more).
    # But we need to handle i values from 1 to n-2 that weren't covered by the vector loop.
    #
    # Actually, the vector loop covers i = 1, 5, 9, ... The scalar loop should cover the rest.
    #
    # Let me use a different approach:
    # - The vector loop covers i where i % 4 == 1 and i < r8
    # - The scalar loop covers all other i from 1 to n-2
    
    # But that's complex. Let me simplify:
    #
    # Actually, I think the plan's intent is:
    # - Vector loop: i = 1, 5, 9, ... while i < r8 (and i <= n-2)
    # - Scalar loop: the remaining i values, i.e., i = 2,3,4, 6,7,8, ... up to n-2
    #
    # But the plan says "Scalar part: i while i < n - 1", which is ambiguous.
    #
    # Let me just implement it correctly:
    # After the vector loop, I'll set rax to the first i that needs scalar processing.
    # The vector loop covered i = 1, 5, 9, ..., up to the largest i < r8 with i ≡ 1 mod 4.
    #
    # For simplicity, let me just do the scalar loop for ALL i from 1 to n-2, but skip the ones
    # already processed by the vector loop. But that's inefficient.
    #
    # Let me just do:
    # - Vector loop for i = 1, 5, 9, ... while i < r8
    # - Scalar loop for i = 2, 3, 4, 6, 7, 8, ... (i.e., all i not ≡ 1 mod 4, or i >= r8)
    
    # Actually, I'll just do the scalar loop for the tail only (i >= r8) and also for the
    # non-vector i values below r8. But that's complex.
    
    # Let me just do a simple scalar loop for ALL interior elements, and skip the vector
    # ones. But I can't easily skip them.
    
    # New approach: I'll do the vector loop, then a scalar loop that starts from rax
    # (which is now >= r8) and goes to n-2. But this misses i = 2,3,4, 6,7,8, etc.
    
    # I think the cleanest approach is:
    # 1. Do the vector loop for i = 1, 5, 9, ... while i < r8
    # 2. Do a scalar loop for ALL i from 1 to n-2, but only process those NOT handled by vector
    #
    # But that's complex. Let me just do the scalar loop for the tail (i >= r8) and accept
    # that I need to also handle the non-vector i values.
    
    # Actually, let me just do the scalar loop for ALL interior elements. The vector loop
    # already wrote to some of them, but that's fine because we're overwriting with the same
    # computation. Wait, no, the vector loop wrote to dst[i..i+3] for i = 1, 5, 9, ...
    # So it wrote to dst[1..4], dst[5..8], etc.
    #
    # If I do a scalar loop for ALL i from 1 to n-2, I'd be overwriting the vector results.
    # But the scalar loop would compute the same values, so it's fine.
    #
    # Wait, but the scalar loop reads from src, not dst. So if I do the scalar loop after
    # the vector loop, and the vector loop wrote to dst, the scalar loop would read from
    # src (which is still the original), so it would compute the same values.
    #
    # But that's wasteful. Let me just do the scalar loop for the tail only.
    
    # I'll set rax to the maximum of (current rax after vector loop) and (the first i not
    # covered by vector). Actually, let me just do the scalar loop from i=1 to n-2, but
    # skip the ones already done by vector.
    
    # This is getting too complex. Let me just do the scalar loop for ALL interior elements,
    # which is simpler and correct (just slower).
    
    # Actually, let me re-think. The vector loop wrote to dst[i..i+3] for i = 1, 5, 9, ...
    # So it covered dst[1..4], dst[5..8], etc.
    #
    # The scalar loop should cover the remaining dst elements: dst[2..4] are already covered
    # by the first vector iteration (i=1 writes to dst[1..4]).
    #
    # Wait, I'm confusing myself. Let me trace through:
    # - Vector loop i=1: reads src[0..4], writes dst[1..4]
    # - Vector loop i=5: reads src[4..8], writes dst[5..8]
    # - etc.
    #
    # So the vector loop covers dst[1..4], dst[5..8], etc.
    #
    # The scalar loop should cover the remaining dst elements, which are none (if n-1 is a
    # multiple of 4) or the tail.
    #
    # But wait, the vector loop's condition is i < r8, where r8 = 1 + ((n-2) & -4).
    # So if n-2 = 10, r8 = 1 + 8 = 9. Vector loop: i = 1, 5.
    # - i=1: writes dst[1..4]
    # - i=5: writes dst[5..8]
    # - i=9: 9 >= 9, stop.
    #
    # So dst[1..8] are covered. dst[9] is not covered (if n-2 = 10, then n = 12, so interior
    # is 1..10, and dst[9,10] are not covered).
    #
    # So the scalar loop should cover dst[9, 10].
    #
    # But what about dst[2,3,4]? They ARE covered by the vector loop (i=1 writes dst[1..4]).
    #
    # So the scalar loop only needs to cover the tail: i from r8 to n-2.
    
    # OK so after the vector loop, rax >= r8. I'll do the scalar loop from rax to n-2.
    # But I need to make sure rax is at least 1.
    
    # Actually, if r8 <= 1, the vector loop didn't run, and rax = 1.
    # If r8 > 1, the vector loop ran, and rax = r8 or more.
    
    # Let me just do the scalar loop from max(rax, 1) to n-2.
    
    # But wait, if r8 = 9 and n-2 = 10, rax = 9 (after the loop, since 9 >= 9).
    # Scalar loop: i = 9, 10. But i=10 is n-2, and the condition is i < n-1, so i=10 is
    # not included. So scalar loop: i = 9.
    
    # Let me just do the scalar loop from rax to n-2 (exclusive), i.e., while rax < r9.
    
    # But I need to make sure rax is at least 1. If r8 <= 1, rax = 1.
    
    # Actually, if n = 3, n-2 = 1, r8 = 1 + (1 & -4) = 1 + 0 = 1. Vector loop: i=1, 1 >= 1,
    # stop. So rax = 1. Scalar loop: i=1, 1 < 2 (n-1), so process i=1. Good.
    
    # Let me proceed with the scalar loop from rax to r9.
    
    # But I need to reset rax if it's less than 1. It shouldn't be, since we start at 1.
    
    # Scalar loop:
    cmp rax, r9
    jge .Lscalar_done
.Lscalar_inner:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # rax = i
    vmovsd xmm0, [rdx + rax*8 - 8]    # src[i-1]
    vmovsd xmm1, [rdx + rax*8]        # src[i]
    vaddsd xmm0, xmm0, xmm1
    vmovsd xmm1, [rdx + rax*8 + 8]    # src[i+1]
    vaddsd xmm0, xmm0, xmm1
    vdivsd xmm0, xmm0, [ymm2]         # divide by 3.0 (use the low lane of ymm2)
    vmovsd [rcx + rax*8], xmm0
    
    inc rax
    cmp rax, r9
    jl .Lscalar_inner
.Lscalar_done:
    
    # Swap rdx and rcx
    xchg rdx, rcx
    
    dec rdi
    jmp .Lhalf_step_loop

.Ldone:
    vzeroupper
    ret
