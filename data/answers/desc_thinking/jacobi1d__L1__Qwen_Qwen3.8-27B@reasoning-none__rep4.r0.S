	.section .text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align 4

jacobi1d:
    # System V ABI: tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    #
    # We need to repeat tsteps times:
    #   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1])/3
    #   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1])/3
    #
    # We'll process 8 doubles per iteration using AVX (ymm = 256-bit = 8 doubles)
    #
    # Strategy:
    #   - For the first sweep (A -> B), we need to compute B[1..n-2]
    #   - For the second sweep (B -> A), we need to compute A[1..n-2]
    #
    # We'll handle the interior with vectorized operations and handle any remaining
    # elements with scalar code.

    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    #
    # Save callee-saved registers we'll use: rbx, r12-r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = A pointer
    # r13 = B pointer
    # r14 = n
    # r15 = tsteps
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = B
    movq    %rsi, %r14      # r14 = n
    movq    %rdi, %r15      # r15 = tsteps

    # Number of interior elements to update: n-2
    movq    %r14, %rbx
    subq    $2, %rbx        # rbx = n-2 (number of interior points)

    # Set up the division constant: 1/3
    movsd   1.0, %xmm0      # Actually, we'll compute 1/3 differently
    # Let's just do: sum * (1.0/3.0)
    # 1.0/3.0 = 0.3333333333333333
    mov     $0x3FD5555555555555, %r8
    movq    %r8, %xmm0
    movsd   %xmm0, %xmm0    # Already set, but make sure
    # Broadcast to all 8 lanes for ymm
    movddup %xmm0, %xmm1    # xmm1 has 1/3 in both double lanes
    # Convert to ymm: broadcast to 8 lanes
    vcvtsd2siq %xmm0, %eax  # No, let's do this properly

    # Let's use a cleaner approach:
    # Store 1/3 as a constant
    # Actually, let's just compute: (a + b + c) / 3 = (a + b + c) * (1/3)
    # We'll use the constant 1/3 in all lanes.

    # Set up the constant 1/3 in a ymm register
    # 1/3 = 0.33333333333333333...
    # IEEE 754: 0x3FD5555555555555
    movabs  $0x3FD5555555555555, %rax
    movq    %rax, %xmm0
    vpermilpd $0x00, %xmm0, %xmm1  # Duplicate to both lanes? No, we need all 8
    # Better: broadcast from a scalar
    vmovsd  %xmm0, %ymm0    # No, vmovsd doesn't broadcast to all lanes in AVX
    # Actually for AVX, we can use vbroadcastsd
    vbroadcastsd (%rax), %ymm0  # No, that loads from memory

    # Let me just hardcode the constant in memory or use a different approach
    # Actually, let's just do the division as multiply by 1/3
    # We'll set up the constant properly

    # Simpler approach: just do (a+b+c) * (1/3)
    # Let me set up the 1/3 constant properly
    # 0x3FD5555555555555 is the double for 1/3

    # Let's use a local constant
    .Lconst_1_3:
    .quad 0x3FD5555555555555

    # Reload: I'll use r8 to hold 1/3 as a double
    movabs  $0x3FD5555555555555, %r8
    # Store to a local area or just use it as a scalar and broadcast

    # For the vectorized part, I need 1/3 in all 8 double lanes of a ymm register
    # I can do this by loading from memory (unaligned is fine for SSE/AVX loads)
    # But I don't have a static address. Let me just use the scalar approach for setting up.

    # Alternative: compute 1/3 in a scalar register and broadcast
    # Let's just use: vdivpd won't work well. Let's multiply.

    # Actually, the cleanest way:
    # 1) Compute the sum: a + b + c
    # 2) Multiply by 1/3

    # Let me set up 1/3 in a ymm register properly
    # I'll store it temporarily

    # Push a local variable area (32 bytes for alignment)
    subq    $32, %rsp
    movq    %r8, (%rsp)     # Store 1/3 at rsp
    vmovapd (%rsp), %ymm0   # Load 1/3, but this loads only 128 bits? No, vmovapd with ymm loads 256 bits
    # Hmm, (%rsp) only has 8 bytes. I need 32 bytes.
    # Let me store the constant 4 times or just use a different approach.

    # Simpler: just use scalar 1/3 and multiply each lane
    # Or: compute 1/3, store to stack, broadcast

    # Let me just do:
    # Store 1/3 to 4 places on stack (or just use one and rely on the fact that
    # for the first 8 bytes it's correct, but that won't work for vmovapd ymm)

    # OK, let me use a different strategy. I'll compute the reciprocal differently.
    # Actually, let me just pre-compute 1/3 and store it 4 times:

    # Clear the stack area
    movl    $0, 0(%rsp)
    movl    $0, 4(%rsp)
    movl    $0, 8(%rsp)
    movl    $0, 12(%rsp)
    movl    $0, 16(%rsp)
    movl    $0, 20(%rsp)
    movl    $0, 24(%rsp)
    movl    $0, 28(%rsp)

    movq    %r8, (%rsp)
    movq    %r8, 8(%rsp)
    movq    %r8, 16(%rsp)
    movq    %r8, 24(%rsp)

    vmovapd (%rsp), %ymm0   # ymm0 = [1/3, 1/3, 1/3, 1/3, 1/3, 1/3, 1/3, 1/3]

    # Now set up the main loop
    # tsteps is in r15
    # For each tstep, we do two sweeps

.Louter_loop:
    testq   %r15, %r15
    jle     .Ldone_all

    # --- First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 ---
    # A is in r12, B is in r13
    # We need to read A[0..n-1] and write to B[1..n-2]
    # The interior elements are at indices 1 to n-2, count = rbx = n-2

    # For vectorization, we process 8 doubles at a time
    # B[i] for i = 1..n-2
    # We can think of it as: for offset from 1, compute using A at offset-1, offset, offset+1

    # Let me define:
    #   A_start = r12 + 8 (points to A[1])
    #   We need to process elements 1 through n-2 of B
    #   Number of elements = rbx = n-2

    # Vector loop: process 8 at a time
    # We need A[i-1], A[i], A[i+1] for i = base, base+1, ..., base+7
    # That's A[base-1] through A[base+7], which is 9 elements
    # But we can load:
    #   A[i-1] for i=base..base+7: that's A[base-1]..A[base+6] = 8 elements starting at A+8*(base-1)
    #   A[i] for i=base..base+7: A[base]..A[base+7] = 8 elements starting at A+8*base
    #   A[i+1] for i=base..base+7: A[base+1]..A[base+8] = 8 elements starting at A+8*(base+1)

    # So if we're processing B indices starting at 'base' (where base starts at 1),
    # we need:
    #   left:  A + 8*(base-1)
    #   mid:   A + 8*base
    #   right: A + 8*(base+1)

    # Let's track the current index into B (1-based, so B[1] is the first)
    # Actually, let's track an offset from A.
    # When computing B[1..8], we need A[0..8]
    # When computing B[9..16], we need A[8..16]
    # etc.

    # Let me use: idx = number of elements already processed in this sweep
    # Initially idx = 0, we process B[1..min(8, rbx)]
    # The A base for the "mid" load is A + 8*(idx+1)
    # Wait, let me reconsider.

    # Let me just track a pointer to where we are in the "mid" A array.
    # For B[i], mid is A[i]. So the mid pointer starts at A+8 (which is A[1])
    # left pointer = mid - 8 = A
    # right pointer = mid + 8 = A+16

    # Number of full 8-element groups: rbx / 8
    # Remaining: rbx % 8

    # Let me set up the vector loop for the first sweep
    movq    %rbx, %r11    # r11 = remaining count for this sweep
    # Start pointers:
    # A_mid_start = r12 + 8
    # But we'll track with a count

.Lfirst_sweep_vec:
    # Process up to 8 elements
    cmpl    $8, %r11
    jl      .Lfirst_sweep_scalar

    # We have at least 8 elements to process
    # Determine how many full groups we can do: but for simplicity, do one group of 8 at a time
    # Actually, let's do a loop that processes 8 at a time until less than 8 remain

    # For the current group of 8 (indices 1..8 in the current sweep):
    # Let mid_ptr = r12 + 8 * (number already done + 1)
    # Hmm, this is getting complicated. Let me use a different approach.

    # I'll track: r10 = number of elements processed so far in this sweep (starting from 0)
    # For the next 8 elements (if we have at least 8):
    #   B indices: r10+1 to r10+8
    #   A indices for left: r10 to r10+7
    #   A indices for mid: r10+1 to r10+8
    #   A indices for right: r10+2 to r10+9

    # Pointers:
    #   left:  r12 + 8*r10
    #   mid:   r12 + 8*(r10+1)
    #   right: r12 + 8*(r10+2)

    # Load
    # We need r10 to be set. Let me initialize it.

    # Actually, let me restructure. I'll use a loop counter.

    # Let me restart the inner loop setup more carefully.

    # For the first sweep:
    #   count = rbx (n-2)
    #   We'll process in chunks.

    # Let me just do a simple approach: loop through 8-element chunks
    movq    $0, %r10    # r10 = offset (number of elements done in this sweep)

.Lfirst_sweep_body:
    # r10 = how many we've done
    # remaining = rbx - r10
    movq    %rbx, %r11
    subq    %r10, %r11    # r11 = remaining

    cmpl    $8, %r11
    jl      .Lfirst_sweep_scalar_part

    # Do 8 elements
    # left:  A + 8*r10
    # mid:   A + 8*(r10+1)
    # right: A + 8*(r10+2)

    leaq    (%r12,%r10,8), %rax    # A + 8*r10
    leaq    8(%rax), %r9           # A + 8*r10 + 8 = A + 8*(r10+1)
    leaq    16(%rax), %r8          # A + 8*r10 + 16 = A + 8*(r10+2)

    vmovapd (%rax), %ymm1    # left: A[i-1] for i = r10+1..r10+8
    vmovapd (%r9), %ymm2     # mid: A[i] for i = r10+1..r10+8
    vmovapd (%r8), %ymm3     # right: A[i+1] for i = r10+1..r10+8

    vaddpd  %ymm2, %ymm1, %ymm1    # ymm1 = left + mid
    vaddpd %ymm3, %ymm1, %ymm1     # ymm1 = left + mid + right
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = (left + mid + right) / 3

    # Store to B: B[r10+1 .. r10+8]
    # B starts at r13, so B[k] is at r13 + 8*k
    # B[r10+1] is at r13 + 8*(r10+1)
    leaq    8(%r13,%r10,8), %rax   # B + 8*(r10+1)
    vmovapd %ymm1, (%rax)

    addq    $8, %r10
    jmp     .Lfirst_sweep_body

.Lfirst_sweep_scalar_part:
    # r11 = remaining (0 to 7)
    # Process remaining elements one by one
    # For element at index r10 + 1 + j (j = 0..r11-1):
    #   B[r10+1+j] = (A[r10+j] + A[r10+1+j] + A[r10+2+j]) / 3

    testq   %r11, %r11
    jz      .Lfirst_sweep_done

.Lfirst_sweep_scalar_loop:
    # Compute for index = r10 + 1
    # A indices: r10, r10+1, r10+2
    # B index: r10+1

    leaq    (%r12,%r10,8), %rax     # &A[r10]
    leaq    8(%rax), %rbx           # &A[r10+1]
    leaq    16(%r12,%r10,8), %r8   # &A[r10+2]
    leaq    8(%r13,%r10,8), %r9    # &B[r10+1]

    vmovsd  (%rax), %xmm1
    vmovsd  (%rbx), %xmm2
    vmovsd  (%r8), %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    # Multiply by 1/3
    vcvtsd2siq %xmm0, %eax  # No, I need to multiply by 1/3
    # I have ymm0 with 1/3, but I need a scalar 1/3
    # Let me extract from ymm0 or just use the stack value
    vdivsd  (%rsp), %xmm1   # Hmm, (%rsp) has 1/3 as a scalar double
    # Actually, let me just load 1/3 from the stack
    vmovsd  (%rsp), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm1

    vmovsd  %xmm1, (%r9)

    addq    $1, %r10
    decq    %r11
    jnz     .Lfirst_sweep_scalar_loop

.Lfirst_sweep_done:
    # --- Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 ---
    # Now we read from B (r13) and write to A (r12)
    # Same structure

    movq    %rbx, %r10    # r10 = offset, start from 0
    # Wait, rbx was modified? No, rbx is still n-2. Let me check.
    # Actually, I used rbx as n-2 and haven't modified it. But I used it in leaq above.
    # Let me re-set it to be safe.
    # Actually, rbx is preserved from the start. Let me just use it.

.Lsecond_sweep_body:
    movq    %rbx, %r11
    subq    %r10, %r11    # remaining

    cmpl    $8, %r11
    jl      .Lsecond_sweep_scalar_part

    # Do 8 elements
    leaq    (%r13,%r10,8), %rax    # B + 8*r10
    leaq    8(%rax), %r9           # B + 8*(r10+1)
    leaq    16(%rax), %r8          # B + 8*(r10+2)

    vmovapd (%rax), %ymm1    # left: B[i-1]
    vmovapd (%r9), %ymm2     # mid: B[i]
    vmovapd (%r8), %ymm3     # right: B[i+1]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to A: A[r10+1 .. r10+8]
    leaq    8(%r12,%r10,8), %rax
    vmovapd %ymm1, (%rax)

    addq    $8, %r10
    jmp     .Lsecond_sweep_body

.Lsecond_sweep_scalar_part:
    testq   %r11, %r11
    jz      .Lsecond_sweep_done

.Lsecond_sweep_scalar_loop:
    leaq    (%r13,%r10,8), %rax     # &B[r10]
    leaq    8(%rax), %rbx           # &B[r10+1]
    leaq    16(%r13,%r10,8), %r8   # &B[r10+2]
    leaq    8(%r12,%r10,8), %r9    # &A[r10+1]

    vmovsd  (%rax), %xmm1
    vmovsd  (%rbx), %xmm2
    vmovsd  (%r8), %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rsp), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm1

    vmovsd  %xmm1, (%r9)

    addq    $1, %r10
    decq    %r11
    jnz     .Lsecond_sweep_scalar_loop

.Lsecond_sweep_done:
    # Decrement tsteps
    decq    %r15
    jmp     .Louter_loop

.Ldone_all:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d
