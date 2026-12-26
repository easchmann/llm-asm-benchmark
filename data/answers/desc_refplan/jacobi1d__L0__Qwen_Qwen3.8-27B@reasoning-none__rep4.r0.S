    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
.Ldouble3:
    .doubles 3.0, 3.0, 3.0, 3.0

    .section .text

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # half_steps = 2 * tsteps
    lea rdi, [rdi + rdi]       # rdi = 2 * tsteps

    # r8 = end of vector part: 1 + ((n - 2) & -4)
    # n - 2 = rsi - 2
    # (n-2) & -4 = (rsi - 2) & ~3
    lea rax, [rsi - 2]
    and rax, -4
    lea r8, [rax + 1]          # r8 = 1 + ((n-2) & -4)

    # r9 = n - 1
    dec rsi                    # rsi was n, now n-1 (but we need to be careful)
    # Wait, let's re-read. rsi = n. We need r9 = n - 1.
    # But we also use rsi in the loop? Let's use different registers.
    # Let me restart with clearer register usage.

    # Let's re-plan registers:
    # rdi = half_steps (2*tsteps)
    # rsi = n (keep original)
    # rdx = src pointer (A initially)
    # rcx = dst pointer (B initially)
    # r8 = vec_end = 1 + ((n-2) & -4)
    # r9 = scalar_end = n - 1
    # rax = loop index i
    # ymm2 = 3.0 broadcast
    # ymm0, ymm1 = temporaries

    # Restore rsi to n
    # Actually let me redo this cleanly.

    # rdi = 2*tsteps
    lea rdi, [rdi + rdi]

    # Compute r8 = 1 + ((n - 2) & -4)
    # n is in rsi
    lea rax, [rsi - 2]         # rax = n - 2
    and rax, -4                 # rax = (n-2) & -4
    lea r8, [rax + 1]          # r8 = 1 + ((n-2) & -4)

    # Compute r9 = n - 1
    lea r9, [rsi - 1]          # r9 = n - 1

    # Load 3.0 into ymm2
    movdqa ymm2, [rip + .Ldouble3]

    # Main loop over half-steps
.half_step_loop:
    test rdi, rdi
    jle .end_half_steps

    # rdx = src, rcx = dst
    # Vector part: i from 1 while i < r8, step 4
    lea rax, [1]               # i = 1
    cmp rax, r8
    jge .scalar_part

    # Precompute src base offsets
    # src[i-1..i+2] at src + 8*i - 8
    # src[i..i+3] at src + 8*i
    # src[i+1..i+4] at src + 8*i + 8
    # dst[i..i+3] at dst + 8*i

.vec_part_loop:
    # i is in rax
    # src + 8*i - 8
    lea rax2, [rdx + rax*8 - 8]
    # Hmm, can't use rax2 in AT&T. Let me use different approach.
    # Use scaled indexed addressing.

    # Actually, let me use rax as i, and compute addresses with lea.

    # Let me restructure. I'll use rax as i.
    # Addresses:
    # src + 8*(i-1) = rdx + (rax-1)*8
    # src + 8*i     = rdx + rax*8
    # src + 8*(i+1) = rdx + (rax+1)*8
    # dst + 8*i     = rcx + rax*8

    # vload:
    # ymm0 = src[i-1], src[i], src[i+1], src[i+2]  -> from rdx + 8*i - 8
    # ymm1 = src[i], src[i+1], src[i+2], src[i+3]  -> from rdx + 8*i
    # temp = src[i+1], src[i+2], src[i+3], src[i+4] -> from rdx + 8*i + 8

    # For src + 8*i - 8: that's rdx + (rax*8 - 8) = rdx + (rax-1)*8
    # I can use: lea tmp, [rdx + rax*8]  then subtract 8
    # Or use: movdqu ymm0, [rdx + rax*8 - 8]  -- but rax*8 - 8 is fine in ModR/M?
    # Actually in AT&T syntax: [rdx + rax*8 - 8] should work.

    movdqu ymm0, [rdx + rax*8 - 8]
    movdqu ymm1, [rdx + rax*8]
    movdqu ymm3, [rdx + rax*8 + 8]

    # ymm0 + ymm1 + ymm3
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3

    # Divide by 3.0
    vdivpd ymm0, ymm0, ymm2

    # Store to dst + 8*i
    movdqu [rcx + rax*8], ymm0

    # Advance i by 4
    add rax, 4
    cmp rax, r8
    jl .vec_part_loop

    # ymm3 was used as temp, make sure we don't need to vzeroupper specific registers
    # Actually, we need to be careful: vzeroupper should be called before returning
    # or before using x87. Since we're just returning, let's call vzeroupper at the end.

.scalar_part:
    # Scalar part: i while i < r9 (n-1)
    # But if we came from vector part, rax is now >= r8. We need to continue from there.
    # If r8 > 1, rax is at r8 (or beyond). We need i to be r8 if r8 > 1, else 1.
    # Actually, if the vector loop didn't run (r8 <= 1), rax is still 1.
    # If the vector loop ran, rax is at r8 (since we exited when rax >= r8).
    # So we just need to start scalar loop from current rax.
    # But wait: if r8 <= 1, the vector loop was skipped, and rax = 1. Good.
    # If r8 > 1, after vector loop rax = r8 (the first value >= r8). Good.

    cmp rax, r9
    jge .half_step_done

.scalar_loop:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # Load three doubles
    movsd xmm0, [rdx + rax*8 - 8]    # src[i-1]
    movsd xmm1, [rdx + rax*8]        # src[i]
    movsd xmm2, [rdx + rax*8 + 8]    # src[i+1]

    addsd xmm0, xmm0, xmm1
    addsd xmm0, xmm0, xmm2

    # Divide by 3.0
    # Need 3.0 as double in xmm. Use ymm2's low element or reload.
    # Actually, let me use a scalar constant.
    # I'll use the low 64 bits of ymm2 which is 3.0.
    # Or just use divsd with a memory operand? That's slower.
    # Let me broadcast 3.0 to a scalar xmm.
    # Actually, I can use: divsd xmm0, [rip + .Ldouble3] -- but that's a 128-bit load?
    # .Ldouble3 has four doubles. The first is 3.0.
    # divsd xmm0, [rip + .Ldouble3] will read the first 8 bytes. Good.

    divsd xmm0, [rip + .Ldouble3]

    movsd [rcx + rax*8], xmm0

    inc rax
    cmp rax, r9
    jl .scalar_loop

.half_step_done:
    # Swap src and dst
    xchg rdx, rcx
    dec rdi
    jmp .half_step_loop

.end_half_steps:
    # After even number of half-steps, rdx and rcx are back to original A and B
    # (since we start with rdx=A, rcx=B, and swap each half-step; 2*tsteps swaps = even = back)

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
