.globl scal
scal:
    # x86-64 System V: rdi = n, xmm0 = a, rsi = x
    # We'll use AVX (ymm) for 4-wide, SSE (xmm) for scalar tail

    # Check for small n or alignment issues - we'll handle generically
    # Since n >= 1, but we want a clean loop. We'll process vectors.

    # Use rax as a copy of n, and use rcx as a pointer index
    movq %rdi, %rax          # rax = n
    testq %rax, %rax
    jle .Ldone               # if n <= 0 (shouldn't happen, but safe)

    # We'll first handle the case where we can do aligned 32-byte accesses.
    # But to keep it simple and correct, we process element-wise with SSE2,
    # but we can use AVX for a 4-wide unrolled loop.

    # Let's do an AVX2 approach: process 4 doubles at a time using ymm.
    # We'll check if we have at least 4 elements.
    cmpq $4, %rax
    jl .Lscalar              # if n < 4, go scalar

    # Check alignment of x: we need 32-byte alignment for ymm loads/stores
    # x is in rsi. If not aligned, we'll do a few scalar elements first.
    movq %rsi, %rcx
    andq $31, %rcx           # mask to check low 5 bits
    testq %rcx, %rcx
    jz .Laligned             # if aligned, go to vector loop

    # If not aligned, process up to 3 elements scalar to align.
    # Compute how many to do: (32 - (rsi & 31))/8
    movq %rsi, %rcx
    andq $31, %rcx           # 0..31
    # elements to skip = (32 - rc) / 8, but if rc=0, then 0
    # We'll just do up to 3 scalar ops
    xorq %rdx, %rdx          # counter = 0
.Lalign_loop:
    cmpq $0, %rax
    jle .Laligned_done
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rax
    incq %rdx
    # check if we are aligned now
    movq %rsi, %rcx
    andq $31, %rcx
    jz .Laligned
    cmpq $3, %rdx           # at most 3, but we stop when aligned or n depleted
    jl .Lalign_loop
.Laligned_done:
    # If after alignment we have 0 or negative n, go to done
    cmpq $0, %rax
    jle .Ldone

.Laligned:
    # Now rsi is 32-byte aligned, and rax >= 4 (but could be less than 4 after alignment? Actually after alignment we have at least 4? 
    # The alignment loop could have consumed up to 3 elements, so rax could be 1..3, but we already check if n<4 at start.
    # To be safe, we'll re-check if rax >= 4.
    cmpq $4, %rax
    jl .Lscalar

    # Vector loop: process 4 doubles (32 bytes)
    vbroadcastsd %xmm0, %ymm0   # replicate a into all lanes
.Lvector_loop:
    # Check if we have at least 4 elements
    cmpq $4, %rax
    jl .Lvector_done
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    subq $4, %rax
    jmp .Lvector_loop
.Lvector_done:
    # Cleanup: zero out upper part of ymm0 to avoid misuse (not needed, we can leave)

    # Now handle remaining elements (0..3)
    cmpq $0, %rax
    jle .Ldone
    # Fall into scalar

.Lscalar:
    # Process one double at a time
    movsd %xmm0, %xmm1         # copy a
.Lscalar_loop:
    cmpq $0, %rax
    jle .Ldone
    movsd (%rsi), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rax
    jmp .Lscalar_loop

.Ldone:
    ret

# Note: We used vmovupd for unaligned loads/stores in vector loop, so alignment is not strictly required.
# The alignment check is only for optimization, but since we use unaligned, we could skip it.
# To simplify, we could just always use vector loop with vmovupd, but we need at least 4 elements.
# The alignment code is unnecessary; we can just check if n>=4 and use unaligned vector ops.
# But I'll keep the alignment check for efficiency - it's optional.

# However, the code above has a bug: after the alignment loop, we might have rax < 4, but we still go to .Laligned which will check and then go to scalar.
# Actually the code works fine. It processes up to 3 scalars to align, then if n>=4 does vector loop, else scalar.

# One improvement: since we use vmovupd, we don't need alignment, but we can still use the vector loop for n>=4.

# Final answer as .S file.
