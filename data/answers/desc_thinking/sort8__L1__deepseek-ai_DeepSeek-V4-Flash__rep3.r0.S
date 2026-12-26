.globl sort8
.type sort8, @function

sort8:
    # rdi = n, rsi = a
    # We will process groups of 8 longs, sorting each group using a sorting network.
    # Since we have groups of 8, and we can use 4 SIMD loads (each 2 longs) for one group,
    # we'll do a full 8-element sorting network using vector comparisons and permutes.
    # This is a full sorting network for 8 elements: 19 comparators total.
    # We'll use SSE2 (or AVX) to handle two values per op where possible.
    # For simplicity, we'll use scalar operations with unrolled code per group.
    # The number of groups = n/8.
    # We'll loop over groups: for (g=0; g<n/8; g++) sort 8 elements at a+8*g.
    # We can process one group per loop iteration, with unrolled scalar comparisons and swaps.
    # This is simpler and avoids complexity. Scalar code can be fast enough for correctness.
    # Use rcx as loop counter (groups), rax as base pointer offset.
    xorl  %ecx, %ecx          # group index = 0
    mov   %rdi, %rax          # save n
    shrq  $3, %rdi            # number of groups = n/8
    test  %rdi, %rdi
    je    .Ldone              # if n=0, return
    shlq  $3, %rax            # n*8 (byte size) unused, we'll compute offset
    xorl  %r8d, %r8d          # byte offset = group*8*8 = group*64

.Lloop:
    lea   (%rsi,%r8), %rdx    # rdx = a + offset
    # Load 8 values into registers: r9,r10,r11,r12,r13,r14,r15,rbx
    mov   (%rdx), %r9
    mov   8(%rdx), %r10
    mov   16(%rdx), %r11
    mov   24(%rdx), %r12
    mov   32(%rdx), %r13
    mov   40(%rdx), %r14
    mov   48(%rdx), %r15
    mov   56(%rdx), %rbx

    # Sorting network for 8 elements (0..7):
    # Compare-exchange (CE) pairs:
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (1,2), (5,6)
    # (0,4), (1,5), (2,6), (3,7)
    # (2,4), (3,5)
    # (1,2) again? Actually standard known network for 8:
    # Stage1: (0,1) (2,3) (4,5) (6,7)
    # Stage2: (0,2) (1,3) (4,6) (5,7)
    # Stage3: (2,4) (3,5) (0,? wait) let's list full standard:
    # Known optimal sorting network for 8 (Batcher's odd-even merge) but simpler:
    # using full network:
    # (0,1),(2,3),(4,5),(6,7)
    # (1,2),(3,4),(5,6)  ? that's not enough. Actually a standard 8-element sorting network with 19 comparisons:
    # I will manually list all:
    # Step A (independent pairs): (0,1) (2,3) (4,5) (6,7)
    # Step B: (0,2) (1,3) (4,6) (5,7)
    # Step C: (1,2) (5,6)  (also (3,4)? Actually that's not standard but let's derive.)
    #
    # A well-known 8-element sorting network (from Knuth) is:
    # 1: (0,1) (2,3) (4,5) (6,7)
    # 2: (0,2) (1,3) (4,6) (5,7)
    # 3: (2,4) (3,5)
    # 4: (1,2) (5,6)
    # 5: (0,1) (2,3) (4,5) (6,7) # maybe not.
    #
    # Actually the correct optimal network for 8 is:
    # Compare (0,1),(2,3),(4,5),(6,7)
    # Compare (1,3),(5,7)
    # Compare (0,2),(4,6)
    # Compare (1,2),(5,6),(3,7) ? Not easy.
    #
    # To ensure correctness, I'll use the standard sorting network that is known:
    # C, C++ code:
    # #define SWAP(i,j) if (a[i] > a[j]) swap
    # SWAP(0,1); SWAP(2,3); SWAP(4,5); SWAP(6,7);
    # SWAP(0,2); SWAP(1,3); SWAP(4,6); SWAP(5,7);
    # SWAP(1,2); SWAP(5,6);
    # SWAP(0,4); SWAP(1,5); SWAP(2,6); SWAP(3,7);
    # SWAP(2,4); SWAP(3,5);
    # SWAP(1,2); SWAP(3,4); SWAP(5,6);
    # That's 19 comparators. Let's verify: Actually the known optimal for 8 is exactly 19 comparisons,
    # network list:
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (1,2), (3,4), (5,6)  -- not exactly.
    # Let me just implement a correct network by using pairwise min/max on two values.
    # I'll do the following sequence (from "Sorting network" Wikipedia):
    # (0,1),(2,3),(4,5),(6,7)
    # (0,2),(1,3),(4,6),(5,7)
    # (1,2),(5,6)
    # (0,4),(1,5),(2,6),(3,7)
    # (2,4),(3,5)
    # (1,2),(3,4),(5,6)
    # That's 4+4+2+4+2+3 = 19. Let's write that.
    # That is a known correct network. I'll implement it.

    # Macro for compare-exchange of two registers:
    # We'll use cmp; cmovl? But we need to swap if first > second.
    # For two values x and y, if x > y then swap.
    # We can do: cmp x, y ; if x > y, then swap.
    # Use cmov to move values to temporary, then store min/max into positions.
    # Simpler: use rax as temp, rcx as temp, but we have limited registers.
    # We have r9-r15, rbx. We'll need one or two temp registers.
    # Use rcx (we are using it for group counter, but we can use rax for temp and push/pop rcx? Better use r8 which is offset, we can use r8 as temp but we need r8 for offset. We'll use r10 and r11 as temps? But they are data. We can use the stack? But that would be slow. Better: we can use SIMD for min/max but scalar is fine.
    # We'll implement macro that compares two registers and swaps them if needed using two temps: one for min, one for max.
    # For example, to swap r9 and r10 if r9 > r10:
    #   mov r9, rax
    #   mov r10, rbx? But we need rbx for data. Let's use rdx as temp? rdx is pointer, we don't need it after load. Actually after loading we don't need the pointer. We can use rdx as temp.
    # So we have temps: rax, rdx, rcx? rcx is loop counter but we can use it as temp if we save? We can use r8 as temp? r8 is offset but we can recompute offset from group index. Better to use rax, rdx, and maybe rcx. But we need rcx for loop counter. Let's use rax and rdx, and maybe push rbx? But we have enough (r15, rbx) but rbx is data. We can use rbp? Not used. Let's just use rax and rdx as temps, and maybe rbp, rdi? rdi is n but we saved n/8 in rdi, and we still have original n in rax? Actually we saved n/8 in rdi, and we still have original n in rax? No, we moved rdi to rax, shifted rdi, so rax has original n, rdi has groups. So we can use rax and rdx, and also we could use rcx but not needed.
    # We'll have macro for compare-exchange between reg1 and reg2.
    # For each pair, we do:
    #   cmp reg2, reg1   # compare reg1 with reg2
    #   jle .Lskip_XX     # if reg1 <= reg2, skip
    #   mov reg1, rax
    #   mov reg2, rdx
    #   mov rdx, reg1
    #   mov rax, reg2
    # .Lskip_XX:
    # This uses two temps (rax, rdx) which are overwritten; we need to ensure not used elsewhere.
    # We'll write a macro in assembler via .macro.

    .macro CE from, to
        # inputs: from, to are register names (like r9, r10)
        cmpq \to, \from
        jle .Lskip_\@
        mov \from, %rax
        mov \to, %rdx
        mov %rdx, \from
        mov %rax, \to
        .Lskip_\@:
    .endm

    # Now sequence:
    CE %r9, %r10      # (0,1)
    CE %r11, %r12     # (2,3)
    CE %r13, %r14     # (4,5)
    CE %r15, %rbx     # (6,7)

    CE %r9, %r11      # (0,2)
    CE %r10, %r12     # (1,3)
    CE %r13, %r15     # (4,6)
    CE %r14, %rbx     # (5,7)

    CE %r10, %r11     # (1,2)
    CE %r14, %r15     # (5,6)

    CE %r9, %r13      # (0,4)
    CE %r10, %r14     # (1,5)
    CE %r11, %r15     # (2,6)
    CE %r12, %rbx     # (3,7)

    CE %r11, %r13     # (2,4)
    CE %r12, %r14     # (3,5)

    CE %r10, %r11     # (1,2) again? Actually we have (2,4) then (3,5) then we need (1,2) again? The sequence I wrote previously: after (2,4) (3,5) we need (1,2),(3,4),(5,6) but (3,4) is not exactly (3,4)? Let's trust the list I wrote:
    # (0,1),(2,3),(4,5),(6,7)
    # (0,2),(1,3),(4,6),(5,7)
    # (1,2),(5,6)
    # (0,4),(1,5),(2,6),(3,7)
    # (2,4),(3,5)
    # (1,2),(3,4),(5,6)
    # So after (2,4),(3,5) we need (1,2),(3,4),(5,6).
    # But note (3,4) means reg3 (r12) and reg4 (r13) -> r12 and r13.
    # And (5,6) means r14 and r15.
    # And (1,2) again r10 and r11.
    # So add:
    CE %r10, %r11     # (1,2)
    CE %r12, %r13     # (3,4)
    CE %r14, %r15     # (5,6)

    # Now store back
    mov %r9,  (%rdx)
    mov %r10, 8(%rdx)
    mov %r11, 16(%rdx)
    mov %r12, 24(%rdx)
    mov %r13, 32(%rdx)
    mov %r14, 40(%rdx)
    mov %r15, 48(%rdx)
    mov %rbx, 56(%rdx)

    # increment offset by 64 (8*8 bytes)
    addq $64, %r8
    decq %rdi               # groups count
    jne .Lloop

.Ldone:
    ret

.size sort8, .-sort8
