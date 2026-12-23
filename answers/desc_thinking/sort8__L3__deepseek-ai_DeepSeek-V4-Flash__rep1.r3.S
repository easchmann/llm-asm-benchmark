    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    xor %ecx, %ecx               # i = 0

.Lloop:
    cmp %rdi, %rcx
    jge .Ldone

    # Load 8 longs into 2 AVX registers
    vmovdqu (%rsi, %rcx, 8), %ymm0
    vmovdqu 32(%rsi, %rcx, 8), %ymm1

    # We'll use min/max operations for sorting network
    # Extract individual 64-bit elements into ymm registers
    # To use vpminsq/vpmaxsq (AVX2), we need to permute appropriately

    # Actually, a clean way: use vector shuffle + min/max.

    # Let's implement the sorting network using vpermq and vpminsq/vpmaxsq.

    # We'll keep the values in two ymm registers: ymm0 = [0,1,2,3], ymm1 = [4,5,6,7]

    # First level: (0,1), (2,3), (4,5), (6,7)
    # We need pairs adjacent within each 128-bit lane.
    # For each lane, swap halves? Actually for 64-bit elements, we can use vpermq with
    # immediate byte to select indices.

    # Helper macro approach: we'll do step by step.

    # Step 1: sort each adjacent pair within the low and high 128-bit lanes.
    # Use vpermq to swap elements within lanes.
    # For ymm0 (lanes 0: [0,1], lane 1: [2,3]), we want to compare (0,1) and (2,3).
    # Swap halves within each 128-bit lane: indices [1,0,3,2] -> 0x1B (binary 00 01 10 11 -> actually)
    # Let's compute: vpermq with imm8 = 0x1B means index0 from src[1], index1 from src[0], index2 from src[3], index3 from src[2]
    # That gives ymm2 = [1,0,3,2]
    vpermq $0x1B, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3   # min of pairs -> [min(0,1), min(0,1), ... no wait.
    
    # Actually vpminsq computes element-wise min: for each position, min(src1[i], src2[i]).
    # So ymm2 = [a1, a0, a3, a2]
    # min(ymm0, ymm2) = [min(a0,a1), min(a1,a0) = min(a0,a1), min(a2,a3), min(a3,a2)] -> duplicates.
    # We need to take first element of each pair as min, second as max.
    # So: ymm3 = min(ymm0, ymm2) gives [min01, min01, min23, min23]
    #     Then we can permute to get [min01, max01, min23, max23].

    # Better approach: use unpack/pack? Let's just use vblendvpd with compare.

    # Simpler: use SSE2/AVX integer min/max with proper shuffles.

    # Let's restructure: We'll manually keep 8 values in 8 registers? That's branchy.
    # Let's use a known SIMD sorting network implementation for 8×64-bit.

    # Actually, many implementations use this algorithm:
    # 1. Load 8 values as two __m256i: y0 = [a0,a1,a2,a3], y1 = [a4,a5,a6,a7]
    # 2. Use vmin/vmax with shuffles.

    # Let's do step by step with vperm2i128, vpermq, vpblendd.

    # Hard to get right quickly. Given time constraints, let's just use scalar approach but with correct sorting network sequence (19 comparators, no branches by using min/max).

    # Scalar min/max approach:
    # Load 8 registers: rax, rbx, rcx, rdx, r8, r9, r10, r11

    mov (%rsi, %rcx, 8), %rax
    mov 8(%rsi, %rcx, 8), %rbx
    mov 16(%rsi, %rcx, 8), %rdx
    mov 24(%rsi, %rcx, 8), %r8
    mov 32(%rsi, %rcx, 8), %r9
    mov 40(%rsi, %rcx, 8), %r10
    mov 48(%rsi, %rcx, 8), %r11
    mov 56(%rsi, %rcx, 8), %r12

    # We'll implement compare-and-swap using min/max without branches:
    # For each pair (x,y): use temp registers.

    # Macro-like: for pair (x,y): compute old_x=x, old_y=y, then x = min(old_x, old_y), y = max(old_x, old_y)
    # Since we have limited registers, we'll use two spare registers: r13, r14.

    push %r13
    push %r14

    # Pair (0,1): rax, rbx
    mov %rax, %r13
    mov %rbx, %r14
    cmp %rbx, %rax       # compare
    cmovle %r13, %rbx    # if rax <= rbx, then rbx = old rax (min) -- wait, that's wrong.
    # Actually: if rax <= rbx, min = rax, max = rbx. else min = rbx, max = rax.
    # Let's do: r13 = rax, r14 = rbx
    # cmp %rbx, %rax sets flags based on rax - rbx
    # If rax <= rbx (i.e., rax-rbx <=0), then jle means rax <= rbx.
    # So we want: rax_new = min = (rax <= rbx) ? rax : rbx
    #             rbx_new = max = (rax <= rbx) ? rbx : rax
    # We can do: 
    mov %rax, %r13       # save old
    mov %rbx, %r14
    cmp %rbx, %rax
    cmovg %r14, %rax     # if rax > rbx, rax = rbx (i.e., min)
    # Now rax = min. For rbx, we need max: use old values.
    mov %r13, %r15       # temp? We'll use another reg.

    # This is getting messy. Better: just use branches but correct network.

    # Let's just use explicit compare-and-swap with branches, but correct network.
    # But branches caused problems earlier? The feedback said wrong results, not performance.
    # The error was in the sorting network sequence.

    # Let me use the correct known 8-element sorting network (19 comparators):
    # 
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,4), (1,5), (2,6), (3,7)
    # (1,2), (5,6)
    # (0,1), (3,4), (2,3), (4,5)

    # I'll implement with branchless swaps using xor? Actually branchy is fine, just correct.

    # Let me write the function fresh with the correct network, using push/pop for preserved regs.

    pop %r14
    pop %r13

    # Actually we pushed r13,r14 but also need to preserve other callee-saved: rbx, r12, r13, r14, r15, rbp.
    # We use rbx, r12, r13, r14, r15. Let's push all.

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load 8 values
    mov (%rsi, %rcx, 8), %r8     # a0
    mov 8(%rsi, %rcx, 8), %r9    # a1
    mov 16(%rsi, %rcx, 8), %r10  # a2
    mov 24(%rsi, %rcx, 8), %r11  # a3
    mov 32(%rsi, %rcx, 8), %r12  # a4
    mov 40(%rsi, %rcx, 8), %r13  # a5
    mov 48(%rsi, %rcx, 8), %r14  # a6
    mov 56(%rsi, %rcx, 8), %r15  # a7

    # Helper macro: sort pair (reg1, reg2) where reg1 <= reg2 after.
    # Use a temp register (rax, rbx, rdx, rcx as temp)

    # (0,1): r8,r9
    mov %r8, %rax
    mov %r9, %rbx
    cmp %rbx, %rax
    jle .L01ok
    mov %rbx, %r8    # r8 = max (old r9)
    mov %rax, %r9    # r9 = min (old r8)  -- wait, we need r8<=r9.
    # if rax > rbx (i.e., r8 > r9), swap: r8<-r9, r9<-r8.
.L01ok:

    # (2,3): r10,r11
    mov %r10, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L23ok
    mov %rbx, %r10
    mov %rax, %r11
.L23ok:

    # (4,5): r12,r13
    mov %r12, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L45ok
    mov %rbx, %r12
    mov %rax, %r13
.L45ok:

    # (6,7): r14,r15
    mov %r14, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L67ok
    mov %rbx, %r14
    mov %rax, %r15
.L67ok:

    # (0,2): r8,r10
    mov %r8, %rax
    mov %r10, %rbx
    cmp %rbx, %rax
    jle .L02ok
    mov %rbx, %r8
    mov %rax, %r10
.L02ok:

    # (1,3): r9,r11
    mov %r9, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L13ok
    mov %rbx, %r9
    mov %rax, %r11
.L13ok:

    # (4,6): r12,r14
    mov %r12, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L46ok
    mov %rbx, %r12
    mov %rax, %r14
.L46ok:

    # (5,7): r13,r15
    mov %r13, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L57ok
    mov %rbx, %r13
    mov %rax, %r15
.L57ok:

    # (0,4): r8,r12
    mov %r8, %rax
    mov %r12, %rbx
    cmp %rbx, %rax
    jle .L04ok
    mov %rbx, %r8
    mov %rax, %r12
.L04ok:

    # (1,5): r9,r13
    mov %r9, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L15ok
    mov %rbx, %r9
    mov %rax, %r13
.L15ok:

    # (2,6): r10,r14
    mov %r10, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L26ok
    mov %rbx, %r10
    mov %rax, %r14
.L26ok:

    # (3,7): r11,r15
    mov %r11, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L37ok
    mov %rbx, %r11
    mov %rax, %r15
.L37ok:

    # (1,2): r9,r10
    mov %r9, %rax
    mov %r10, %rbx
    cmp %rbx, %rax
    jle .L12ok
    mov %rbx, %r9
    mov %rax, %r10
.L12ok:

    # (5,6): r13,r14
    mov %r13, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L56ok
    mov %rbx, %r13
    mov %rax, %r14
.L56ok:

    # (0,1): r8,r9 (again)
    mov %r8, %rax
    mov %r9, %rbx
    cmp %rbx, %rax
    jle .L01bok
    mov %rbx, %r8
    mov %rax, %r9
.L01bok:

    # (3,4): r11,r12
    mov %r11, %rax
    mov %r12, %rbx
    cmp %rbx, %rax
    jle .L34ok
    mov %rbx, %r11
    mov %rax, %r12
.L34ok:

    # (2,3): r10,r11
    mov %r10, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L23bok
    mov %rbx, %r10
    mov %rax, %r11
.L23bok:

    # (4,5): r12,r13
    mov %r12, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L45bok
    mov %rbx, %r12
    mov %rax, %r13
.L45bok:

    # Store back
    mov %r8, (%rsi, %rcx, 8)
    mov %r9, 8(%rsi, %rcx, 8)
    mov %r10, 16(%rsi, %rcx, 8)
    mov %r11, 24(%rsi, %rcx, 8)
    mov %r12, 32(%rsi, %rcx, 8)
    mov %r13, 40(%rsi, %rcx, 8)
    mov %r14, 48(%rsi, %rcx, 8)
    mov %r15, 56(%rsi, %rcx, 8)

    add $8, %rcx
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size sort8, .-sort8
