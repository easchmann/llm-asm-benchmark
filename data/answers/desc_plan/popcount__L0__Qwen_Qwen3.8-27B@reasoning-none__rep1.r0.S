# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

    .section .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Allocate 32 bytes for potential alignment / spill if needed (not strictly needed with YMM)
    # We'll just use registers primarily.

    movq    %rdi, %r14    # r14 = n (loop counter)
    movq    %rsi, %r12    # r12 = pointer to a
    movq    %rdx, %r13    # r13 = pointer to counts

    # Check if n is 0 (though problem says n >= 1, good practice)
    testq   %r14, %r14
    jz      .Ldone

    # Determine how many full 4-element blocks we can process
    # We need to handle unaligned accesses safely, so we use vmovdqu
    # Main loop: process 4 elements at a time using AVX2 (256-bit, 4 x 64-bit)
    
    # We need masks for the popcount algorithm
    # m55 = 0x5555555555555555
    # m33 = 0x3333333333333333
    # m0f = 0x0f0f0f0f0f0f0f0f
    
    # Since we can't easily load constants into YMM without setting them up,
    # and we don't want to spill to stack for constants in the hot loop,
    # we will load them once into registers if possible, or just use them inline.
    # Actually, vmovdqu requires a memory operand or a register. We can load into YMM once.
    
    # Let's prepare the masks in YMM registers
    # We'll use ymm0, ymm1, ymm2 for the algorithm
    # We need to set the masks. Since we can't use immediate moves to YMM for 64-bit constants directly in all cases,
    # we'll load from a .rodata section or build them.
    
    # For simplicity and to avoid .rodata references in the main loop body (keeping it tight),
    # we can load the masks from memory. But setting up 3 masks in .rodata and loading them every iteration is wasteful.
    # Better: Load the masks into registers once before the loop? No, we need them every iteration.
    # Actually, we can keep them in registers if we don't overwrite them.
    # Let's use ymm5, ymm6, ymm7 for masks (they are caller-saved, so we don't need to save/restore them,
    # but we must ensure we don't destroy ymm0-ymm3 which we use for data, and ymm4 is free too).
    # Wait, the mask values are constants. We can load them from .rodata into YMM registers once,
    # then use those registers in the loop.
    
    # Let's define the masks in .rodata
    # Actually, we can just load them into YMM registers at the start and keep them there.
    
    # m55: 0x5555555555555555 5555555555555555 5555555555555555 5555555555555555
    # m33: 0x3333333333333333 3333333333333333 3333333333333333 3333333333333333
    # m0f: 0x0f0f0f0f0f0f0f0f 0f0f0f0f0f0f0f0f 0f0f0f0f0f0f0f0f 0f0f0f0f0f0f0f0f
    
    # We'll load these into ymm5, ymm6, ymm7
    # But we need to define them in .rodata first. Let's add a .rodata section.
    
    # Actually, we can use the fact that we can construct these with vmovd and vinserti128?
    # Too complex. Let's just reference .rodata.
    
    # Since we are in a single file, we can define the constants.
    
    # Let's check: can we use vmovdqu with a constant? No, only from memory or register.
    # So we need .rodata.
    
    # We'll add the constants to .rodata and load them.
    
    # However, loading 3 masks from memory into registers at the start is fine.
    # Then in the loop, we use those registers.
    
    # Let's assume we have the masks in ymm5 (m55), ymm6 (m33), ymm7 (m0f)
    
    # But wait, we need to ensure these registers are available.
    # ymm5-ymm7 are caller-saved, so we don't need to save them, but we must set them up.
    
    # Let's set them up before the loop.
    
    # Since we don't have a .rodata section yet in the code, let's add one.
    # But we can also just load the constants using movabs and vmovd/vinsert?
    # movabs $0x5555555555555555, %rax
    # vmovd %eax, %xmm0  # only loads 32 bits
    # This is getting messy.
    
    # Alternative: We can avoid the .rodata section by using the following trick:
    # The masks are repeating patterns.
    # For m55, we can do:
    #   vmovd $0x55555555, %xmm0
    #   vpmovsxbw %xmm0, %ymm0? No, that sign-extends.
    #   vpmovzxbw? That zero-extends bytes.
    #   If we load 0x55555555, the bytes are 55 55 55 55.
    #   vpmovzxbw will give 0x0055005500550055. Not quite.
    #   We need 0x5555555555555555.
    #   vpmovzxwd? 0x5555 -> 0x0000555500005555. No.
    #   vpmovzxdq? 0x55555555 -> 0x0000000055555555. No.
    
    # Actually, the easiest way is to use .rodata. Let's do that.
    
    # But wait, the problem asks for a single .S file. We can define .rodata within it.
    
    # Let's structure the code:
    # 1. Save registers
    # 2. Load masks from .rodata into ymm5, ymm6, ymm7
    # 3. Main loop (4 at a time)
    # 4. Tail loop (scalar)
    # 5. Restore registers
    
    # Let's define the .rodata section at the end or beginning.
    
    # Actually, we can avoid .rodata by using the following:
    # Since we are allowed to use AVX2, we can use vpbroadcastb/q? No.
    # Let's just use .rodata. It's clean.
    
    # However, to keep the code simple and avoid potential issues with .rodata references in some assemblers without proper linking,
    # and since the masks are simple, let's try to build them in registers.
    
    # We can use:
    #   movabs $0x5555555555555555, %rax
    #   vmovq %rax, %xmm0
    #   vinserti128 $1, %xmm0, %xmm0, %ymm0
    # This works! And we only need to do it once.
    
    # Let's do that for the three masks.
    
    # Set up masks in ymm5, ymm6, ymm7
    movabs  $0x5555555555555555, %rax
    vmovq   %rax, %xmm5
    vinserti128 $1, %xmm5, %xmm5, %ymm5   # ymm5 = m55
    
    movabs  $0x3333333333333333, %rax
    vmovq   %rax, %xmm6
    vinserti128 $1, %xmm6, %xmm6, %ymm6   # ymm6 = m33
    
    movabs  $0x0f0f0f0f0f0f0f0f, %rax
    vmovq   %rax, %xmm7
    vinserti128 $1, %xmm7, %xmm7, %ymm7   # ymm7 = m0f

    # Now we can start the main loop
    # We process 4 elements at a time if r14 >= 4
    
.Lmain_loop:
    cmpq    $4, %r14
    jl      .Ltail_loop
    
    # Load 4 x 64-bit from r12
    vmovdqu %ymm0(%r12), %ymm0
    
    # Popcount algorithm for 4 x 64-bit in ymm0
    # Step 1: c = c - ((c >> 1) & 0x5555...)
    vpsrliq $1, %ymm0, %ymm1        # ymm1 = ymm0 >> 1
    vpand   %ymm5, %ymm1, %ymm1     # ymm1 = ymm1 & m55
    vpsubq  %ymm1, %ymm0, %ymm0     # ymm0 = ymm0 - ymm1
    
    # Step 2: c = (c & 0x3333...) + ((c >> 2) & 0x3333...)
    vpand   %ymm6, %ymm0, %ymm1     # ymm1 = ymm0 & m33
    vpsrliq $2, %ymm0, %ymm2        # ymm2 = ymm0 >> 2
    vpand   %ymm6, %ymm2, %ymm2     # ymm2 = ymm2 & m33
    vpaddq  %ymm1, %ymm2, %ymm0     # ymm0 = ymm1 + ymm2
    
    # Step 3: c = (c + (c >> 4)) & 0x0f0f...
    vpsrliq $4, %ymm0, %ymm1        # ymm1 = ymm0 >> 4
    vpaddq  %ymm0, %ymm1, %ymm0     # ymm0 = ymm0 + ymm1
    vpand   %ymm7, %ymm0, %ymm0     # ymm0 = ymm0 & m0f
    
    # Now, ymm0 has 16 nibbles per 64-bit lane, each with a 4-bit count.
    # We need to sum the 16 nibbles for each 64-bit lane.
    # Standard method: multiply by 0x0101010101010101 and shift right 56.
    # But AVX2 doesn't have 64-bit multiply.
    # Alternative: Use horizontal adds or shifts.
    
    # Let's use the following:
    # c = _mm256_slli_epi64(c, 8) ... no.
    # We can do:
    #   c = (c & 0x0000ffff0000ffff) + ((c >> 16) & 0x0000ffff0000ffff)
    #   c = (c & 0x00000000ffffffff) + ((c >> 32) & 0x00000000ffffffff)
    #   c = (c & 0x000000000000ffff) + ((c >> 48) & 0x000000000000ffff)
    #   c = (c & 0x00000000000000ff)
    # This reduces 16 nibbles to 1 byte.
    
    # Let's implement this:
    # Mask 0x0000ffff0000ffff
    movabs  $0x0000ffff0000ffff, %rax
    vmovq   %rax, %xmm1
    vinserti128 $1, %xmm1, %xmm1, %ymm1   # ymm1 = 0x0000ffff0000ffff
    
    vpand   %ymm1, %ymm0, %ymm2
    vpsrliq $16, %ymm0, %ymm3
    vpand   %ymm1, %ymm3, %ymm3
    vpaddq  %ymm2, %ymm3, %ymm0
    
    # Mask 0x00000000ffffffff
    movabs  $0x00000000ffffffff, %rax
    vmovq   %rax, %xmm1
    vinserti128 $1, %xmm1, %xmm1, %ymm1   # ymm1 = 0x00000000ffffffff
    
    vpand   %ymm1, %ymm0, %ymm2
    vpsrliq $32, %ymm0, %ymm3
    vpand   %ymm1, %ymm3, %ymm3
    vpaddq  %ymm2, %ymm3, %ymm0
    
    # Mask 0x000000000000ffff
    movabs  $0x000000000000ffff, %rax
    vmovq   %rax, %xmm1
    vinserti128 $1, %xmm1, %xmm1, %ymm1   # ymm1 = 0x000000000000ffff
    
    vpand   %ymm1, %ymm0, %ymm2
    vpsrliq $48, %ymm0, %ymm3
    vpand   %ymm1, %ymm3, %ymm3
    vpaddq  %ymm2, %ymm3, %ymm0
    
    # Now, each 64-bit lane has the popcount in the low 8 bits (well, low 16 bits, but high 8 are zero).
    # Actually, since we summed nibbles, the result is at most 16*15=240, which fits in 8 bits.
    # But we have it in the low 16 bits. We need to zero out the high 48 bits to ensure it's a proper 64-bit count.
    # But since counts is long (64-bit), and the value is small, it's fine.
    # However, we should ensure that the high bits are zero.
    # Let's mask with 0x00000000000000ff
    movabs  $0x00000000000000ff, %rax
    vmovq   %rax, %xmm1
    vinserti128 $1, %xmm1, %xmm1, %ymm1   # ymm1 = 0x00000000000000ff
    vpand   %ymm1, %ymm0, %ymm0
    
    # Store 4 x 64-bit to r13
    vmovdqu %ymm0, %ymm0(%r13)
    
    # Update pointers and counter
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14
    jmp     .Lmain_loop

.Ltail_loop:
    testq   %r14, %r14
    jz      .Ldone
    
    # Process 1 element at a time
    movq    (%r12), %r8       # load 64-bit value
    
    # Scalar popcount for r8
    # We'll use the same algorithm or a simpler one.
    # For a single 64-bit value, we can use:
    # c = 0
    # while (v) { v &= v-1; c++ }
    # But that's a loop. Alternatively, use the parallel bit-count method.
    # Since it's only up to 3 elements, a simple loop is fine, but let's use the same method for consistency.
    
    # Let's use the POPCNT instruction if available? No, we can't assume it.
    # So we'll use the software method.
    
    # For a scalar, we can do:
    movq    %r8, %r9
    movabs  $0x5555555555555555, %r10
    movabs  $0x3333333333333333, %r11
    movabs  $0x0f0f0f0f0f0f0f0f, %rbx  # We saved rbx, so we can use it here
    
    # Step 1
    movq    %r9, %r15
    shrq    $1, %r15
    andq    %r10, %r15
    subq    %r15, %r9
    
    # Step 2
    movq    %r9, %r15
    andq    %r11, %r15
    movq    %r9, %r9
    shrq    $2, %r9
    andq    %r11, %r9
    addq    %r15, %r9
    
    # Step 3
    movq    %r9, %r15
    shrq    $4, %r15
    addq    %r9, %r15
    andq    %rbx, %r9  # Wait, I used rbx for m0f, but I need to add r9 and r15 first
    # Let's redo:
    # We have r9 = c, r15 = c >> 4
    addq    %r9, %r15
    andq    %rbx, %r15
    movq    %r15, %r9
    
    # Now reduce the nibbles
    # Mask 0x0000ffff0000ffff
    movabs  $0x0000ffff0000ffff, %r10
    andq    %r10, %r15
    movq    %r9, %r11
    shrq    $16, %r11
    andq    %r10, %r11
    addq    %r15, %r11
    movq    %r11, %r9
    
    # Mask 0x00000000ffffffff
    movabs  $0x00000000ffffffff, %r10
    andq    %r10, %r15
    movq    %r9, %r11
    shrq    $32, %r11
    andq    %r10, %r11
    addq    %r15, %r11
    movq    %r11, %r9
    
    # Mask 0x000000000000ffff
    movabs  $0x000000000000ffff, %r10
    andq    %r10, %r15
    movq    %r9, %r11
    shrq    $48, %r11
    andq    %r10, %r11
    addq    %r15, %r11
    movq    %r11, %r9
    
    # Mask 0x00000000000000ff
    movabs  $0x00000000000000ff, %r10
    andq    %r10, %r9
    
    # Store
    movq    %r9, (%r13)
    
    # Update
    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %r14
    jmp     .Ltail_loop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
