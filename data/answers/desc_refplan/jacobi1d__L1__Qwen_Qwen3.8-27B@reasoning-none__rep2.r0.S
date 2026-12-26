    .file   "jacobi1d.S"
    .globl  jacobi1d
    .type   jacobi1d, @function

    .text

    .section .rodata
    .align 32
L3.0:
    .dword  0x4008000000000000  # 3.0 as 64-bit float, replicated 4 times
    .dword  0x4008000000000000
    .dword  0x4008000000000000
    .dword  0x4008000000000000

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps: 2 * tsteps
    shl     $1, %rdi          # rdi = 2 * tsteps

    # rax = i (current index)
    # r8 = end of vector part: 1 + ((n-2) & -4)
    # r9 = n - 1 (end of interior, exclusive bound for scalar loop)

    mov     %rsi, %r9
    dec     %r9               # r9 = n - 1

    # Compute vector end:
    # interior count = n - 2
    # vector end = 1 + ((n - 2) & -4)
    # = 1 + ((n - 2) & ~3)
    mov     %rsi, %r8
    dec     %r8               # r8 = n - 1
    dec     %r8               # r8 = n - 2
    and     $-4, %r8          # r8 = (n - 2) & -4
    inc     %r8               # r8 = 1 + ((n - 2) & -4)

    # Load 3.0 broadcast
    # Use vpbroadcastq from a 64-bit constant
    movl    $.L3.0, %r11
    vbroadcastsd  (%r11), %ymm2

    # Main loop over half-steps
.Lhalf_loop:
    test    %rdi, %rdi
    jle     .Ldone

    # Vector part: i from 1 while i < r8, step 4
    mov     $1, %rax
.Lvec_loop:
    cmp     %r8, %rax
    jge     .Lvec_done

    # src = rdx, dst = rcx
    # base_src = rdx, base_dst = rcx
    # For index i (rax):
    #   load src[i-1..i+2] from rdx + 8*(i-1)
    #   load src[i..i+3]   from rdx + 8*i
    #   load src[i+1..i+4] from rdx + 8*(i+1)

    mov     %rax, %r10
    shl     $3, %r10          # r10 = 8 * i

    # src[i-1..i+2]: rdx + 8*(i-1) = rdx + r10 - 8
    vmovupd (%rdx, %r10, 1), %ymm0      # Wait, this is 8*i, not 8*(i-1)
    # Let me recalculate: I need rdx + 8*(i-1) = rdx - 8 + 8*i
    # So: (%rdx, %r10, 1) - 8 => can't do that directly in AT&T with SIB
    # Better: precompute offsets

    # Actually, let me just compute the three addresses:
    # addr1 = rdx + 8*(i-1)
    # addr2 = rdx + 8*i
    # addr3 = rdx + 8*(i+1)

    # Use lea or just arithmetic
    mov     %r10, %r11
    sub     $8, %r11          # r11 = 8*(i-1)

    vmovupd (%rdx, %r11, 1), %ymm0      # src[i-1..i+2]
    vmovupd (%rdx, %r10, 1), %ymm1      # src[i..i+3]

    # addr3 = rdx + 8*(i+1) = rdx + r10 + 8
    # Can't do that directly. Let's compute:
    mov     %r10, %r11
    add     $8, %r11          # r11 = 8*(i+1)

    vmovupd (%rdx, %r11, 1), %ymm3      # Wait, I only have ymm0-ymm3 plus ymm2 for 3.0
    # Let me use different registers. ymm2 is 3.0. Use ymm0, ymm1, ymm3, ymm4, etc.

    # Actually let me redo: I need three source vectors and one destination.
    # ymm2 = 3.0
    # ymm0, ymm1, ymm3 for the three source loads, then combine

    # Hmm, I used ymm3 above. Let me be more careful.
    # Let me restart the vector loop body cleanly.

    jmp .Lvec_loop_restart

.Lvec_loop_restart:
    # We are at i = rax
    # Compute 8*i
    mov     %rax, %r10
    shl     $3, %r10          # r10 = 8*i

    # addr_minus = rdx + 8*(i-1) = rdx + r10 - 8
    lea     -8(%rdx, %r10, 1), %r11
    # Hmm, AT&T: lea -8(%rdx, %r10, 1), %r11 means r11 = rdx + r10*1 - 8
    # But r10 = 8*i, so rdx + 8*i - 8 = rdx + 8*(i-1). Good.

    vmovupd (%r11), %ymm0     # src[i-1..i+2]

    # addr_mid = rdx + 8*i
    vmovupd (%rdx, %r10, 1), %ymm1  # src[i..i+3]

    # addr_plus = rdx + 8*(i+1) = rdx + r10 + 8
    lea     8(%rdx, %r10, 1), %r11
    vmovupd (%r11), %ymm3     # src[i+1..i+4]

    # Sum: ymm0 + ymm1 + ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd  %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3] = rcx + 8*i
    vmovupd %ymm0, (%rcx, %r10, 1)

    # Increment i by 4
    add     $4, %rax
    cmp     %r8, %rax
    jl      .Lvec_loop_restart

.Lvec_done:
    # Scalar part: i from rax while i < n-1 (r9)
    # Note: rax is at the end of vector part (>= r8). We need to start scalar from
    # where vector left off. But r8 = 1 + ((n-2)&-4), which is the first index NOT
    # covered by vectors. So rax should be r8 at this point if we started at 1 and
    # incremented by 4 until >= r8. But if n-2 < 4, r8 could be 1, and rax starts at 1.
    # Actually, if r8 <= 1, the vector loop doesn't execute, and rax = 1.
    # The scalar loop should start at max(rax, 1) but rax is already at least 1.
    # Wait: if n = 3, n-2 = 1, r8 = 1 + (1 & -4) = 1 + 0 = 1.
    # Vector loop: i=1, compare with r8=1, jge triggers, so no vector iterations. rax = 1.
    # Scalar loop: i=1, i < n-1 = 2, so we process i=1. Good.

    # But what if r8 > 1? Say n = 6, n-2 = 4, r8 = 1 + 4 = 5.
    # Vector loop processes i=1 (4 elements: 1,2,3,4). rax becomes 5.
    # Scalar loop: i=5, i < n-1 = 5? No, 5 < 5 is false. So no scalar iterations.
    # But n=6 means interior is 1,2,3,4. All done by vector. Correct.

    # If n = 7, n-2 = 5, r8 = 1 + (5 & -4) = 1 + 4 = 5.
    # Vector: i=1, processes 1-4. rax = 5.
    # Scalar: i=5, i < 6, process i=5. Then i=6, i < 6 false. Done.
    # Interior is 1-5. Correct.

.Lscalar_loop:
    cmp     %r9, %rax
    jge     .Lscalar_done

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    mov     %rax, %r10
    shl     $3, %r10          # r10 = 8*i

    lea     -8(%rdx, %r10, 1), %r11
    movsd   (%r11), %xmm0

    movsd   (%rdx, %r10, 1), %xmm1

    lea     8(%rdx, %r10, 1), %r11
    movsd   (%r11), %xmm3

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0

    # Convert ymm2 to xmm for scalar? ymm2 has 3.0 in all lanes.
    # We can use vxorpd %ymm1, %ymm1, %ymm1 then ... no.
    # Just use the lower 128 bits of ymm2 which is 3.0.
    # We need to divide xmm0 by 3.0. We can do:
    #   vmovddup? No, we need a scalar divide.
    # Use: divsd %xmm2, %xmm0 where xmm2 = 3.0
    # Let's set up xmm2 as 3.0 scalar. Actually, ymm2's lower 64 bits is 3.0.
    # We can extract or just use:
    #   vmovsd from memory, or
    #   Use the fact that ymm2 lower qword is 3.0. In AVX, we can do:
    #   Actually, simplest: store 3.0 in a separate scalar constant, or
    #   Use: vxorpd %ymm1, %ymm1, %ymm1; ... no.
    # Let me just load 3.0 as scalar.

    # Actually, I can use: 
    #   vmovsd  $0x4008000000000000 - no, can't immediate.
    # Let me just use the .rodata value.
    # Or better: since I already have ymm2 = broadcast 3.0, the lower 128 bits 
    # contains two copies of 3.0. For scalar div, I need just one.
    # I'll create a scalar 3.0:

    # Let me just use a separate load. Or use:
    #   vextractf128 $1, %ymm2, %ymm1  -> no, that gives upper 128
    #   vextractf128 $0, %ymm2, %ymm1  -> lower 128, which has 3.0, 3.0
    # Then divsd uses only lower 64 bits of the source.

    # Actually, divsd %xmm2, %xmm0: uses lower 64 of %xmm2 as divisor.
    # If I do vextractf128 $0, %ymm2, %ymm1, then xmm1 has 3.0 in lower 64 bits.
    # But I don't want to clobber ymm1. Let me use a different approach.

    # Simplest: just reload 3.0 as scalar from memory each time, or
    # set up a scalar 3.0 once. Let me just use a dedicated scalar constant.

    # Actually, let me just do:
    #   vdivsd  %xmm2, %xmm0, %xmm0  where I ensure xmm2 = 3.0

    # Let me set up: at the start, also load 3.0 into a scalar register.
    # But I don't want to add more setup. Let me just extract.

    # For now, use:
    vextractf128  $0, %ymm2, %ymm1   # ymm1 = 3.0, 3.0 (lower 128 of ymm2)
    divsd   %xmm1, %xmm0            # xmm0 = xmm0 / 3.0

    # Store
    movsd   %xmm0, (%rcx, %r10, 1)

    inc     %rax
    jmp     .Lscalar_loop

.Lscalar_done:
    # Swap src and dst
    xchg    %rdx, %rcx

    # Decrement half-step counter
    dec     %rdi
    jmp     .Lhalf_loop

.Ldone:
    # After even number of half-steps, pointers are back to original A and B
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
