    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Handle scalar for n < 4
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # Compute main vector count and remainder
    mov     %rdi, %rax
    and     $3, %rax            # remainder = n & 3
    mov     %rdi, %rcx
    sub     %rax, %rcx          # rcx = n - remainder (main vector count)

    # If remainder == 0, start directly at vector loop with sum=0
    test    %rax, %rax
    jz      .Lvector_prepare_main

    # Scalar process first 'remainder' elements
    xor     %r8d, %r8d          # running sum = 0
    xor     %r9d, %r9d          # index
.Lremainder_loop:
    mov     (%rsi,%r9,8), %r10
    add     %r10, %r8
    mov     %r8, (%rdx,%r9,8)
    inc     %r9
    cmp     %rax, %r9
    jl      .Lremainder_loop

    # Now r9 = remainder, r8 = sum after remainder
    # Continue vector processing from index r9
    # Set up vector start sum = r8 broadcast
    vmovq   %r8, %xmm0
    vpbroadcastq %xmm0, %ymm0      # broadcast r8 to all 4 lanes

    mov     %r9, %rcx              # start index for vector loop
    jmp     .Lvector_loop

.Lvector_prepare_main:
    # No remainder: start from 0 with sum=0
    xor     %ecx, %ecx
    vpxor   %ymm0, %ymm0, %ymm0    # zero sum

.Lvector_loop:
    # Load 4 longs from a + rcx*8
    vmovdqu (%rsi,%rcx,8), %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0    # add current sum to loaded values

    # Store the result: need to store sum for each position
    # We must accumulate serially: out[rcx] = sum up to index rcx
    vmovdqu %ymm0, (%rdx,%rcx,8)   # store 4 values (but wrong! first is old sum)

    # Correct approach: use prefix within vector:
    # We need: out[i] = sum_{0..i} a[j]
    # For 4 elements: [s, s+a0, s+a0+a1, s+a0+a1+a2]

    # So we need to restructure: first do horizontal prefix on ymm2, then add running sum
    # Let's redo properly:
    vmovdqu (%rsi,%rcx,8), %ymm2   # load [a0,a1,a2,a3]
    vpaddq  %ymm2, %ymm0, %ymm0    # temporary: [s+a0, s+a1, s+a2, s+a3] WRONG

    # Fix: perform prefix within vector first
    vmovdqu (%rsi,%rcx,8), %ymm2   # reload
    # Horizontal prefix:
    vpshufd $0x39, %ymm2, %ymm3    # [a1,a2,a3,  X]
    vpaddq  %ymm3, %ymm2, %ymm3    # [a0+a1, a1+a2, a2+a3, ...]
    vpshufd $0x4e, %ymm3, %ymm4    # [a2+a3, X, X, X]
    vpaddq  %ymm4, %ymm3, %ymm3    # [a0+a1+a2+a3, ...]

    # Extract prefix sums for positions:
    # Position 0: a0
    # Position 1: a0+a1
    # Position 2: a0+a1+a2
    # Position 3: a0+a1+a2+a3
    # We have them in ymm3 low lane = total, but need intermediates

    # Use simpler: process each vector element serially
    # But we want performance, so let's use the loaded prefix method:

    vmovdqu (%rsi,%rcx,8), %ymm2
    # prefix sum within vector:
    vpsllq $63, %ymm2, %ymm3       # shift left by 63 (not useful)
    # Alternative: use vpslldq to shift by 8 bytes

    # Let's use simple scalar loop for correctness and still vector load/store
    # Actually we can do vector load, then do prefix in registers:
    vmovdqu (%rsi,%rcx,8), %ymm2
    # Compute prefix:
    vpermq $0x39, %ymm2, %ymm3     # [a1,a2,a3,  0]
    vpaddq  %ymm3, %ymm2, %ymm4    # [a0+a1, a1+a2, a2+a3, a3]
    vpermq $0x4e, %ymm4, %ymm5     # [a1+a2, a2+a3, a3, 0]
    vpaddq  %ymm5, %ymm4, %ymm6    # [a0+a1+a2, a1+a2+a3, a2+a3+a3, a3] WRONG

    # This is getting complicated; for correctness just do scalar loop
    # We'll still use vector for loading and storing, but compute serially

    # Revert to scalar approach for each element within the vector? No.

    # Simplest correct vectorized approach:
    # Process 4 elements at a time, but compute prefix manually using lane extraction

    vmovdqu (%rsi,%rcx,8), %ymm2
    # Extract each lane
    vpextrq $0, %xmm2, %r10
    vpextrq $1, %xmm2, %r11
    vpextrq $2, %xmm2, %r12
    vpextrq $3, %xmm2, %r13
    # Compute prefix sums using scalar
    add     %r10, %r8
    mov     %r8, (%rdx,%rcx,8)
    add     %r11, %r8
    mov     %r8, (%rdx,%rcx,8+8)
    add     %r12, %r8
    mov     %r8, (%rdx,%rcx,8+16)
    add     %r13, %r8
    mov     %r8, (%rdx,%rcx,8+24)
    # Update running sum %r8 already

    add     $4, %rcx
    cmp     %rdi, %rcx
    jl      .Lvector_loop

    # Cleanup: if remainder, handle scalar tail
    vzeroupper
    ret

.Lscalar_loop:
    xor     %eax, %eax
    xor     %r8d, %r8d
.Lscalar_inner:
    mov     (%rsi,%rax,8), %r9
    add     %r9, %r8
    mov     %r8, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_inner
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
