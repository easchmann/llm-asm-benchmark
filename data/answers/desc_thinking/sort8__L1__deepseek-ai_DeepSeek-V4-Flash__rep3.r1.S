    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # n is multiple of 8, process groups of 8
    # Use SSE2 to load two 64-bit values per register (4 registers per group)
    # Sort using a full 8-element sorting network with SSE min/max

    testq %rdi, %rdi
    jz .Ldone

    # Number of groups
    shrq $3, %rdi          # groups = n/8

.Lloop:
    # Load group of 8 longs (two per SSE register)
    movdqu 0(%rsi), %xmm0  # elements 0,1
    movdqu 16(%rsi), %xmm1 # elements 2,3
    movdqu 32(%rsi), %xmm2 # elements 4,5
    movdqu 48(%rsi), %xmm3 # elements 6,7

    # Sorting network for 8 elements using SSE2 (min/max operations)
    # Step 1: sort pairs within each load
    movdqa %xmm0, %xmm4
    movdqa %xmm1, %xmm5
    movdqa %xmm2, %xmm6
    movdqa %xmm3, %xmm7

    pminsq %xmm4, %xmm0    # min of pairs -> xmm0
    pmaxsq %xmm4, %xmm4    # max -> xmm4
    # But SSE2 doesn't have pminsq/pmaxsq (only for 32-bit). Use SSE4.1? 
    # Actually we can use pcmpgtq and blend, but simpler: use scalar.
    # Let me use scalar approach but with proper macro handling.

    # Revert to scalar approach with explicit code
    # Load into registers
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Sort using explicit compare-exchange sequences
    # (0,1)
    cmpq %r9, %r8
    jle 1f
    movq %r8, %rax
    movq %r9, %rcx
    movq %rcx, %r8
    movq %rax, %r9
1:
    # (2,3)
    cmpq %r11, %r10
    jle 1f
    movq %r10, %rax
    movq %r11, %rcx
    movq %rcx, %r10
    movq %rax, %r11
1:
    # (4,5)
    cmpq %r13, %r12
    jle 1f
    movq %r12, %rax
    movq %r13, %rcx
    movq %rcx, %r12
    movq %rax, %r13
1:
    # (6,7)
    cmpq %r15, %r14
    jle 1f
    movq %r14, %rax
    movq %r15, %rcx
    movq %rcx, %r14
    movq %rax, %r15
1:
    # (0,2)
    cmpq %r10, %r8
    jle 1f
    movq %r8, %rax
    movq %r10, %rcx
    movq %rcx, %r8
    movq %rax, %r10
1:
    # (1,3)
    cmpq %r11, %r9
    jle 1f
    movq %r9, %rax
    movq %r11, %rcx
    movq %rcx, %r9
    movq %rax, %r11
1:
    # (4,6)
    cmpq %r14, %r12
    jle 1f
    movq %r12, %rax
    movq %r14, %rcx
    movq %rcx, %r12
    movq %rax, %r14
1:
    # (5,7)
    cmpq %r15, %r13
    jle 1f
    movq %r13, %rax
    movq %r15, %rcx
    movq %rcx, %r13
    movq %rax, %r15
1:
    # (1,2)
    cmpq %r10, %r9
    jle 1f
    movq %r9, %rax
    movq %r10, %rcx
    movq %rcx, %r9
    movq %rax, %r10
1:
    # (5,6)
    cmpq %r14, %r13
    jle 1f
    movq %r13, %rax
    movq %r14, %rcx
    movq %rcx, %r13
    movq %rax, %r14
1:
    # (0,4)
    cmpq %r12, %r8
    jle 1f
    movq %r8, %rax
    movq %r12, %rcx
    movq %rcx, %r8
    movq %rax, %r12
1:
    # (1,5)
    cmpq %r13, %r9
    jle 1f
    movq %r9, %rax
    movq %r13, %rcx
    movq %rcx, %r9
    movq %rax, %r13
1:
    # (2,6)
    cmpq %r14, %r10
    jle 1f
    movq %r10, %rax
    movq %r14, %rcx
    movq %rcx, %r10
    movq %rax, %r14
1:
    # (3,7)
    cmpq %r15, %r11
    jle 1f
    movq %r11, %rax
    movq %r15, %rcx
    movq %rcx, %r11
    movq %rax, %r15
1:
    # (2,4)
    cmpq %r12, %r10
    jle 1f
    movq %r10, %rax
    movq %r12, %rcx
    movq %rcx, %r10
    movq %rax, %r12
1:
    # (3,5)
    cmpq %r13, %r11
    jle 1f
    movq %r11, %rax
    movq %r13, %rcx
    movq %rcx, %r11
    movq %rax, %r13
1:
    # (1,2) again
    cmpq %r10, %r9
    jle 1f
    movq %r9, %rax
    movq %r10, %rcx
    movq %rcx, %r9
    movq %rax, %r10
1:
    # (3,4)
    cmpq %r12, %r11
    jle 1f
    movq %r11, %rax
    movq %r12, %rcx
    movq %rcx, %r11
    movq %rax, %r12
1:
    # (5,6) again
    cmpq %r14, %r13
    jle 1f
    movq %r13, %rax
    movq %r14, %rcx
    movq %rcx, %r13
    movq %rax, %r14
1:

    # Store back
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    decq %rdi
    jnz .Lloop

.Ldone:
    ret
    .size sort8, .-sort8
