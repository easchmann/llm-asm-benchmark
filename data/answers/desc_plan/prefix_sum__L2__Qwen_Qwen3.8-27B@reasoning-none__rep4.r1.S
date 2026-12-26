# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
# void prefix_sum(long n, const long *a, long *out)
#
# Arguments (System V):
#   %rdi = n
#   %rsi = a
#   %rdx = out
#
# Uses AVX2 for 8-wide vector processing, with a scalar tail loop.

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   %rdi = n
    #   %rsi = a (const long *)
    #   %rdx = out (long *)

    # Move n into %rcx as loop counter (number of elements processed so far)
    movq    %rdi, %rcx

    # Set up pointers
    movq    %rsi, %r8       # %r8 = pointer to current a element
    movq    %rdx, %r9       # %r9 = pointer to current out element

    # Initialize scalar carry to 0
    xorq    %rax, %rax

    # If n is 0, just return (though spec says n >= 1)
    testq   %rcx, %rcx
    jle     .Ldone

    # Main vector loop: process 8 elements at a time.
    # Continue while remaining elements >= 8.

.Lvec_loop:
    # Check if we have at least 8 more elements
    # If (%rdi - %rcx) < 8, exit vector loop
    movq    %rdi, %r10
    subq    %rcx, %r10
    cmpq    $8, %r10
    jl      .Lscalar_start

    # Load 8 longs from a + i (aligned to 8-byte boundaries, but unaligned safe)
    # %r8 points to a[i]
    vmovupd %r8(%rip), %ymm0

    # Broadcast carry from %rax to %ymm1 and add to %ymm0
    # Use vbroadcastsd with a temporary? Actually, vbroadcastq needs a 64-bit source.
    # In GAS, vbroadcastq is supported as part of AVX2. Let's check syntax.
    # Actually, vbroadcastq $src, $dst is valid in AT&T.
    # Wait, the error said "no such instruction". This might be a GAS version issue or syntax.
    # Alternative: Use vbroadcastsd with a 32-bit part? No, we need 64-bit.
    # Let's try: vmovq %rax, %xmm1 then vbroadcastq %xmm1, %ymm1?
    # Or simply: 
    #   vmovq %rax, %xmm1
    #   vbroadcastq %xmm1, %ymm1
    # This should work.
    
    vmovq     %rax, %xmm1
    vbroadcastq %xmm1, %ymm1
    vaddq     %ymm1, %ymm0, %ymm0

    # Inclusive scan within the 8-element vector:
    # Step 1: v[j] += v[j-1] for j >= 1 (shift left by 1 lane = 8 bytes)
    # vpslldq is the correct instruction for byte shifts within a ymm register in AVX2.
    vpslldq $8,  %ymm0, %ymm1
    vaddq   %ymm1, %ymm0, %ymm0

    # Step 2: v[j] += v[j-2] for j >= 2 (shift left by 2 lanes = 16 bytes)
    vpslldq $16, %ymm0, %ymm1
    vaddq   %ymm1, %ymm0, %ymm0

    # Step 3: v[j] += v[j-4] for j >= 4 (shift left by 4 lanes = 32 bytes)
    vpslldq $32, %ymm0, %ymm1
    vaddq   %ymm1, %ymm0, %ymm0

    # Store 8 results to out
    vmovupd %ymm0, %r9(%rip)

    # Extract last lane (lane 7) of %ymm0 as new carry
    # vpextrq $7, %ymm0, %rax is valid in AVX2.
    # The error said "operand size mismatch". 
    # In AT&T syntax, vpextrq is: vpextrq $index, $src, $dst
    # But sometimes GAS requires explicit size or different encoding.
    # Let's use vpextrq $7, %ymm0, %rax. If that fails, maybe use vextracti128.
    # Actually, vpextrq $7, %ymm0, %rax should be fine. 
    # Wait, the error might be because vpextrq is not recognized by older GAS.
    # Alternative: vextracti128 $1, %ymm0, %xmm1 then vpextrq $1, %xmm1, %rax.
    
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rax

    # Update pointers and counter
    # Advance %r8 by 8 * 8 = 64 bytes
    leaq    64(%r8), %r8
    # Advance %r9 by 8 * 8 = 64 bytes
    leaq    64(%r9), %r9
    addq    $8, %rcx

    jmp     .Lvec_loop

.Lscalar_start:
    # Scalar tail loop: process remaining elements one by one.
    # While %rcx < %rdi (i.e., n)

.Lscalar_loop:
    cmpq    %rcx, %rdi
    jge     .Ldone

    # Load a[%rcx]
    movq    %r8(%rip), %r10

    # Add carry
    addq    %rax, %r10

    # Store to out[%rcx]
    movq    %r10, %r9(%rip)

    # Update carry
    movq    %r10, %rax

    # Advance
    incq    %rcx
    addq    $8, %r8
    addq    $8, %r9

    jmp     .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
