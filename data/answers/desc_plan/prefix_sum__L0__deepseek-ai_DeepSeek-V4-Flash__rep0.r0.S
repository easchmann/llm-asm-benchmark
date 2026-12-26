/* prefix_sum.S */
.globl prefix_sum
.text

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # No caller-saved registers need saving (we only use volatile ones)

    # Handle n = 0? Not needed per spec (n >= 1), but safe to just return
    testq %rdi, %rdi
    jz .Ldone

    # ---- Vector loop: process floor(n/4)*4 elements ----
    # Compute vec_count = n & ~3
    movq %rdi, %rcx
    andq $-4, %rcx            # rcx = floor(n/4)*4
    jz .Lscalar_only           # if 0, skip vector loop

    # End pointer for vector loop: a + vec_count*8
    leaq (%rsi,%rcx,8), %r8

    # Vector accumulator = 0
    vpxor %ymm0, %ymm0, %ymm0

.Lvector_loop:
    # Load 4 longs from (rsi)
    vmovdqu (%rsi), %ymm1
    # Add to accumulator
    vpaddq %ymm1, %ymm0, %ymm0
    # Store to out
    vmovdqu %ymm0, (%rdx)
    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    # Loop condition: rsi < r8
    cmpq %r8, %rsi
    jb .Lvector_loop

    # Extract last lane of accumulator (lane 3) into rax
    # Permute lane 3 to lane 0, then vmovq
    vpermq $0x39, %ymm0, %ymm0   # lane3 -> lane0
    vmovq %xmm0, %rax

.Lscalar_only:
    # rax currently holds the running sum from vector part (or 0 if skipped)
    # Compute rem = n - vec_count
    # rdx points to next out position, rsi to next a position
    # Use rcx = vec_count (0 if skipped)
    movq %rdi, %r9
    subq %rcx, %r9              # r9 = rem

    # If rem == 0, done
    testq %r9, %r9
    jz .Ldone

.Lscalar_loop:
    # Load a[i], add to rax, store to out[i]
    addq (%rsi), %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                    # clear upper ymm bits for cleanliness
    ret
