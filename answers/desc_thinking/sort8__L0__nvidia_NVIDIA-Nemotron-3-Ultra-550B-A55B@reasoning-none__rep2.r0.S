.section .text
.global sort8
.type sort8, @function
sort8:
    pushq %rbp
    movq %rsp, %rbp

    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    # n is multiple of 8
    # Process 8 elements per iteration
    movq %rdi, %rcx         # rcx = n
    shrq $3, %rcx           # rcx = n/8 (number of groups)
    testq %rcx, %rcx
    jz .Lend

    # Network comparison pairs as 4-byte immediate values (i, j)
    # We will use a lookup table in .rodata
    leaq .Lnet(%rip), %r10  # r10 = base of NET table (19 pairs * 2 bytes = 38 bytes)

.Louter:
    # rsi points to current group of 8 longs
    # Load 8 elements into YMM0
    vmovdqu (%rsi), %ymm0

    # Pointer to network table
    movq %r10, %r11

    # 19 comparison-swap steps
    # We'll unroll the loop manually for performance
    # Each step: extract i, j, compare-swap elements i and j in ymm0

    # Macro-like sequence for each comparator
    # Use VPERMQ to swap lanes if needed, but simpler: extract to GP regs, compare, blend
    # However, we can use VPERMD with control mask to swap two 64-bit lanes.
    # Since we only have 4 lanes in YMM for 64-bit (AVX2), but we have 8 elements.
    # Actually VMOVDQU loads 4 qwords (256 bits). Wait: 8 longs = 64 bytes = 512 bits.
    # AVX2 YMM is 256 bits = 4 longs. So we need two YMM registers or use ZMM (AVX-512) but not allowed.
    # Therefore we must process 8 elements using two YMM registers or use memory.
    # Simpler: keep in memory and do scalar? But requirement allows SSE2/AVX/AVX2.
    # We can load 8 elements into two YMM registers: low 4 in ymm0, high 4 in ymm1.
    # But comparators cross between low and high halves.
    # Alternative: load into 8 XMM registers? Too many.
    # Better: use a sorting network on 8 elements with vector operations.
    # Since 8 elements = 512 bits, and AVX2 max 256 bits, we cannot hold all 8 in one vector.
    # We'll load into 4 XMM registers? Or use memory-based compare-swap with scalar instructions.
    # Given complexity, and n is runtime, but we can implement the network using scalar registers.
    # Use 8 general purpose registers to hold the 8 values.
    # That's feasible: 8 registers: rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15.
    # But rsi, rdi, rcx, r10, r11 are used. We have plenty.
    # Let's load 8 values into r8-r15.

    # Actually, we are inside .Louter loop. Let's load 8 elements into registers.
    # We'll use r8-r15 for the 8 values.
    # But we must preserve r10 (net table), r11 (net pointer), rcx (outer loop counter), rsi (array pointer).
    # So we can use r8, r9, r12, r13, r14, r15, and maybe rax, rdx.
    # Let's do:

    # Load 8 longs from memory into registers
    movq (%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r12
    movq 24(%rsi), %r13
    movq 32(%rsi), %r14
    movq 40(%rsi), %r15
    movq 48(%rsi), %rax
    movq 56(%rsi), %rdx

    # Now perform 19 compare-swap steps using the NET table.
    # We'll hardcode the sequence for speed.
    # NET = {
    # {0,1}, {2,3}, {4,5}, {6,7}, {0,2}, {1,3}, {4,6}, {5,7},
    # {1,2}, {5,6}, {0,4}, {3,7}, {1,5}, {2,6}, {1,4}, {3,6},
    # {2,4}, {3,5}, {3,4}
    # }
    # Indices: 0:r8, 1:r9, 2:r12, 3:r13, 4:r14, 5:r15, 6:rax, 7:rdx

    # Step 0: {0,1} -> r8, r9
    cmpq %r9, %r8
    jle .L0
    xchgq %r9, %r8
.L0:
    # Step 1: {2,3} -> r12, r13
    cmpq %r13, %r12
    jle .L1
    xchgq %r13, %r12
.L1:
    # Step 2: {4,5} -> r14, r15
    cmpq %r15, %r14
    jle .L2
    xchgq %r15, %r14
.L2:
    # Step 3: {6,7} -> rax, rdx
    cmpq %rdx, %rax
    jle .L3
    xchgq %rdx, %rax
.L3:
    # Step 4: {0,2} -> r8, r12
    cmpq %r12, %r8
    jle .L4
    xchgq %r12, %r8
.L4:
    # Step 5: {1,3} -> r9, r13
    cmpq %r13, %r9
    jle .L5
    xchgq %r13, %r9
.L5:
    # Step 6: {4,6} -> r14, rax
    cmpq %rax, %r14
    jle .L6
    xchgq %rax, %r14
.L6:
    # Step 7: {5,7} -> r15, rdx
    cmpq %rdx, %r15
    jle .L7
    xchgq %rdx, %r15
.L7:
    # Step 8: {1,2} -> r9, r12
    cmpq %r12, %r9
    jle .L8
    xchgq %r12, %r9
.L8:
    # Step 9: {5,6} -> r15, rax
    cmpq %rax, %r15
    jle .L9
    xchgq %rax, %r15
.L9:
    # Step 10: {0,4} -> r8, r14
    cmpq %r14, %r8
    jle .L10
    xchgq %r14, %r8
.L10:
    # Step 11: {3,7} -> r13, rdx
    cmpq %rdx, %r13
    jle .L11
    xchgq %rdx, %r13
.L11:
    # Step 12: {1,5} -> r9, r15
    cmpq %r15, %r9
    jle .L12
    xchgq %r15, %r9
.L12:
    # Step 13: {2,6} -> r12, rax
    cmpq %rax, %r12
    jle .L13
    xchgq %rax, %r12
.L13:
    # Step 14: {1,4} -> r9, r14
    cmpq %r14, %r9
    jle .L14
    xchgq %r14, %r9
.L14:
    # Step 15: {3,6} -> r13, rax
    cmpq %rax, %r13
    jle .L15
    xchgq %rax, %r13
.L15:
    # Step 16: {2,4} -> r12, r14
    cmpq %r14, %r12
    jle .L16
    xchgq %r14, %r12
.L16:
    # Step 17: {3,5} -> r13, r15
    cmpq %r15, %r13
    jle .L17
    xchgq %r15, %r13
.L17:
    # Step 18: {3,4} -> r13, r14
    cmpq %r14, %r13
    jle .L18
    xchgq %r14, %r13
.L18:

    # Store back 8 sorted elements
    movq %r8, (%rsi)
    movq %r9, 8(%rsi)
    movq %r12, 16(%rsi)
    movq %r13, 24(%rsi)
    movq %r14, 32(%rsi)
    movq %r15, 40(%rsi)
    movq %rax, 48(%rsi)
    movq %rdx, 56(%rsi)

    # Advance to next group
    addq $64, %rsi        # 8 * 8 bytes
    decq %rcx
    jnz .Louter

.Lend:
    popq %rbp
    ret

.section .rodata
.align 16
.Lnet:
    .byte 0, 1
    .byte 2, 3
    .byte 4, 5
    .byte 6, 7
    .byte 0, 2
    .byte 1, 3
    .byte 4, 6
    .byte 5, 7
    .byte 1, 2
    .byte 5, 6
    .byte 0, 4
    .byte 3, 7
    .byte 1, 5
    .byte 2, 6
    .byte 1, 4
    .byte 3, 6
    .byte 2, 4
    .byte 3, 5
    .byte 3, 4

.size sort8, .-sort8
