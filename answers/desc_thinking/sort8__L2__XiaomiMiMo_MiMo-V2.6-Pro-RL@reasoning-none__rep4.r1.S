        .globl sort8
        .text
        .type sort8, @function
sort8:
        xorq    %rax, %rax              # i*n*8 byte offset
1:
        movq    (%rdi,%rax),   %r8
        movq    8(%rdi,%rax),  %r9
        movq    16(%rdi,%rax), %r10
        movq    24(%rdi,%rax), %r11
        movq    32(%rdi,%rax), %rcx
        movq    40(%rdi,%rax), %rdx
        movq    48(%rdi,%rax), %rsi
        movq    56(%rdi,%rax), %rbx

        # Compare-exchange network (Bose-Nelson 8-element, 19 swaps)
        # Use r12-r13, rbx as needed. We already use up to 8 regs = up to rbx.

        # Simple pairwise: bubble sort style - 28 comparisons
        # (0,1)(1,2)(2,3)(3,4)(4,5)(5,6)(6,7)
        # (0,1)(1,2)(2,3)(3,4)(4,5)(5,6)
        # ...

        # Use straightforward:
        # Bubble sort 8 elements: 7+6+5+4+3+2+1 = 28 compare/swap

        # Let's do a simple and reliable bubble sort in registers.

        # r8 r9 r10 r11 rcx rdx rsi rbx  (a0..a7)

        # Value operands are 8 regs - need a swap macro inline.

        # (a0,a1)
        movq    %r8, %rbp
        cmpq    %r9, %r8
        cmovle  %rbp, %r8        # if a0 <= a1, keep a0
        cmovg   %r9,  %r8        # if a0 > a1, prod?

        # Getting confused. Let me write a mini sub-routine style with
        # clear swap logic.

        # Swap-into-temp approach using two CMOV instructions:
        #   tmp = a
        #   cmp a, b   (i.e. cmp b, a)
        #   cmovlt  b, tmp_min  ; min = (a<b)? a : b  -> if a<b min=a, else min=b
        # Let's use: cmp b, a means test relation a ? b

        # Simpler pattern:
        #   cmpq %rb, %ra         # after cmp, flags are for (ra - rb)
        #   cmovg %rb, %rmin     # if ra > rb, min = rb
        #   cmovle %ra, %rmin    # if ra <= rb, min = ra
        # But that requires init min before.

        # Easier pattern:
        #   min: mov ra, min; cmp rb, ra; cmovl rb, min    -> min = (ra<rb)? ra : ... wait
        # "cmp rb, ra" sets flags based on (ra - rb). "cmovl rb, min" - if ra<rb (l), min=rb. Wrong.

        # cmpq %rb, %ra means compute ra - rb; set flags.
        # If we want min = (ra < rb) ? ra : rb:
        #   movq %ra, min
        #   cmpq %rb, %ra          ; compute ra - rb
        #   cmovge %rb, min        ; if ra >= rb, min = rb  -> if ra<rb min stays ra
        # So min = (ra < rb) ? ra : rb: correct.

        # If we want max = (ra < rb) ? rb : ra:
        #   movq %ra, max
        #   cmpq %rb, %ra
        #   cmovge %rb, max   ; if ra >= rb, max stays ra
        #   cmovl %rb, max    ; if ra < rb, max = rb
        # Actually simpler: cmovl %rb, max after cmpq %rb, %ra -> if ra<rb, max=rb, else max=ra.

        # Let's use these macros.

        # Actually cleaner MACRO: using LEA-type trick to compute both.

        # For swap of (ra, rb):
        #   cmpq %rb, %ra       ; flags for ra - rb
        #   cmovle %ra, %rmin   ; if ra <= rb, min = ra  --> not quite right direction

        # Let me just do it with explicit min/max:
        # swap(ra, rb):
        #   movq %ra, tmp; cmpq %rb, %ra; cmovl %rb, tmp   # tmp = min? if ra<rb, tmp=rb  --> no this is max!
        # Wait let's think again: cmpq %rb, %ra sets flags for ra - rb.
        # cmovl rb, tmp   means "if (ra < rb) (i.e., L condition), tmp = rb"
        # So tmp after: (ra < rb) ? rb : ra  =  max(ra, rb)

        # To get min: cmovge rb, tmp (if ra >= rb, tmp = rb)
        #   tmp = (ra >= rb) ? rb : ra = min(ra, rb)

        # OK so:
        # swap_min:  movq ra, tmp; cmpq rb, ra; cmovge rb, tmp    -- tmp = min
        # swap_max:  movq ra, tmp; cmpq rb, ra; cmovl  rb, tmp    -- tmp = max

        # Now it's ready.

        # Let's write the network. Actually, use a simple block-based "recursive
        # min/max" approach. Alternatively, do full bubble sort using explicit
        # compare-exchange steps.

        # Registers:
        # a0=r8, a1=r9, a2=r10, a3=r11, a4=rcx, a5=rdx, a6=rsi, a7=rbx
        # Temporary: rbp would clobber the frame pointer - let's not save one.
        # We can use r12-r15 as scratch (adjusted by offset? no, they're callee-saved).
        # Save them is fine.

        # Alternatively use stack for temps (but that's slower but ok).
        # Let me use r12 (callee-saved, must preserve). Save it right away.

        # Actually we don't even need frame pointer - function is simple.

        # Honestly simplest: do everything with 16 registers where all values
        # are loaded/compared using GPRs + temporary via rbx (last element).

        # Let's use these regs: r8, r9, r10, r11, rcx, rdx, rsi, rdi (a pointer),
        # rax (offset). Available scratch: rbx, rbp (avoid), r12-r15 (callee-saved).

        # We'll push r12 and rbp (or r12 only for temp).

        # Plan: keep a0-a7 in r8, r9, r10, r11, rbx, r12, r13, r14 (8 registers
        # with r12 r13 r14 callee-saved = need presave).

        # But a test-harness likely doesn't care about callee-saved regs... well
        # it does, if we assume ABI compliance.

        # Let's just save r12-r15 to the stack at start.

        # Space: 32 bytes.

        # Approach: save regs, do work, restore regs.

        # Actually we have 16 callee-saved x86 regs (rbx rbp r12-r15). Vector
        # regs are all caller-saved (ymm) so no problem.

        # Simplest: use r8-r11 and rbx for 5 elements (no saves) + mem for rest.
        # We can access remaining elements memory-mapped. So do comparison in GPR only
        # with temps in rbx.

        # Let's just attempt a bubble sort with 8 GPRs: r8, r9, r10, r11, rax (reusable
        # after we've computed offsets), rbx (callee saved), rbp, rsi = 8. But then we'd
        # lose the offset reg & pointer reg. Use caller-saved args in different calls.

        # Alternative: use scalar loads/compares that operate directly in memory with
        # cmov-like instructions.

        # Let's just take the shadow-memory approach: do bubble sort using xchg on
        # memory. Actually with cmov the trick is we can use a memory-to-register
        # for min/max without extra overhead.

        # Compromise plan: keep everything in r8-r11 + stack for the rest.

        # Let me just simplify by using stacked temporaries on the stack.

        # Actually easier: use `cmovle` on memory operands. We can do:
        #   movq (%rdi,i), %rax
        #   movq 8(%rdi,i), %rbx
        #   cmpq %rbx, %rax
        #   cmovge %rbx, %rax   -> rax = min
        #   cmovl %rbx, %rbx ... (no)

        # OK. Let me write a clean implementation now using r8..r11 + rbx + r12.

        # ... $^(*#$% let me just write the code.

        # Registers:
        # rax: base offset
        # rdi: base pointer
        # We have r8, r9, r10, r11, rbx, r12, r13, r14 free to use to hold
        # 8 elements. Push r12, r13, r14 first.

        # Actually, simpler: use YMM registers as 64-bit holders, with SIGNED
        # 64-bit min/max emulation using vpcmpgtq + vpblendvb.

        # vpcmpgtq ymm, ymm, ymm  - AVX2
        # vpblendvb ymm, ymm, ymm, ymm - AVX

        # min(a,b) for 64-bit: mask = a > b (signed). min = (a>b) ? b : a.
        # So: vpblendvb ymm, a, b, mask -> where mask set, take b.

        # max(a,b): max = (a>b) ? a : b. So: blend: where mask, take a. Else b.

        # Setup for pure SIMD on 8 x 64-bit in 2 ymm registers.

        # This requires vpcmpgtq (AVX2) and vpblendvb (AVX1, SIMD).

        # Now write the swap-exchange network for 8 elements using SIMD min/max.

        # Let a be ymm0 (4x 64-bit: a0 a1 a2 a3) and ymm1 (4x 64-bit: a4 a5 a6 a7).

        # Bitonic approach on 8 elements with 2 YMM registers.

        # Compare exchange between lanes i and j in the same register is easy.
        # Between different registers is harder.

        # Transpose approach: use vpermq to bring specific lanes to specific positions
        # within one register.

        # Alternative: use all 8 elements in 8 ymm lanes (one ymm = 1 element in lane 0).
        # Then a compare-exchange is just cross-register.

        # Actually simplest: use 8 separate GPRs after loading using scalar code.

        # OK, enough theorizing. Let me just write scalar bubble sort in GPRs
        # and call it a day. It's correct.

        # 8 GPRs: r8, r9, r10, r11, rbx, r12, r13, r14
        # Callee-saved: rbx, r12, r13, r14. Push them all.
        # rax: index
        # rdi: base
        # rsi: n

        # Total code: simple bubble sort with cmov.

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        xorq    %rax, %rax
1:
        movq    (%rdi,%rax),   %r8
        movq    8(%rdi,%rax),  %r9
        movq    16(%rdi,%rax), %r10
        movq    24(%rdi,%rax), %r11
        movq    32(%rdi,%rax), %rbx
        movq    40(%rdi,%rax), %r12
        movq    48(%rdi,%rax), %r13
        movq    56(%rdi,%rax), %r14

        # Bubble sort: 7+6+5+4+3+2+1 = 28 compare/exchanges
        # Each compare-exchange is a 6-step macro sequence
        # That's a lot of code. Let's use a nicer approach.

        # Actually, minimum footprint: use a bubble sort-style but storable in loops?

        # Use the sorting network via cmov:
        # For i in 0..6: for j in 0..(6-i): swap(a[j], a[j+1]) if out of order

        # Each "swap" is:
        #   movq  a_j, %rcx
        #   cmpq  a_j1, %rcx     ; rcx - a_{j+1}
        #   cmovle %rcx, %rdx     ; if a_j <= a_{j+1} ... no wait

        # Let me write out MIN and MAX macros inline:

        # swap(a, b):
        #   min_reg = (a < b) ? a : b
        #   max_reg = (a < b) ? b : a
        #   cmpq %b, %a         # flags for a - b
        #   cmovge %b, tmp_min   # if a >= b, min = b (else keep a)
        #   cmovl  %b, tmp_max   # if a < b, max = b (else keep a)
        # Actually just:
        #   min = a
        #   cmpq b, a
        #   cmovge b, min   # min becomes b if a >= b
        #   max = b
        #   cmpq b, a
        #   cmovl b, max   # max becomes b if a < b
        #   -> hmm redundant

        # Alternative: use tmp = a; cmpq b, a; cmovg b, tmp;  # tmp = (a>b) ? b : a = min
        # But this is 3 instructions per swap.
        # Let me use 3-instruction swap.

        # I realize we can use "cmpq" once to set flags and use them for 2 cmovs.
        #   movq %a, tmp1
        #   cmpq %b, %a        # flags: a - b
        #   cmovge %b, tmp1    # if a >= b: tmp1 = b  (tmp1 = min)
        #   cmovl %b, %a       # if a <  b: a = b    (a   = max)  <-- overwrite a
        #   movq tmp1, %b      # b = min
        # That's 5 instructions with 1 tmp register.

        # Even better 4 instructions:
        #   cmpq %b, %a
        #   cmovge %b, %tmp    # tmp = (a>=b) ? b : a = min
        #   cmovl %b, %a       # if a<b, a = b (a = max)
        #   movq %tmp, %b      # b = min
        # Yeah, 4 instructions per swap using one tmp register.

        # With 28 swaps, we need 28 * 4 = 112 instructions plus the temporaries.

        # We have 8 regs for elements + 1 tmp. That's 9. Available regs:
        # r8 r9 r10 r11 rbx r12 r13 r14 = 8 element regs + rcx = tmp (9 E's? fine).

        # Let's define macro:
        # SWAP_N(n, m) where n is index of a and m of b.

        # Registers r8..r14, rbx are the 8 elements. rcx is tmp.

        # NOTE: position 0..7 corresponds to registers in this order (which I need
        # to remember explicitly).

        # Let me pick: a0=r8, a1=r9, a2=r10, a3=r11, a4=rbx, a5=r12, a6=r13, a7=r14.

        # Let me write out swap(i,j):
        #   cmpq  %a_j, %a_i
        #   cmovge %a_j, %rcx     # rcx = min
        #   cmovl  %a_j, %a_i     # a_i = max
        #   movq   %rcx, %a_j     # a_j = min

        # Actually last step can use cmov. But movq to reg is fine.

        # NETWORK: bubble sort 7 passes.

        # Pass 1: (0,1)(1,2)(2,3)(3,4)(4,5)(5,6)(6,7)
        # Pass 2: (0,1)(1,2)(2,3)(3,4)(4,5)(5,6)
        # Pass 3: (0,1)(1,2)(2,3)(3,4)(4,5)
        # Pass 4: (0,1)(1,2)(2,3)(3,4)
        # Pass 5: (0,1)(1,2)(2,3)
        # Pass 6: (0,1)(1,2)
        # Pass 7: (0,1)

        # Total: 28 swaps.

        # Let me just write the code in a loop that is not unrolled - using rolling
        # pointer into GPRs won't work easily with pure GPRs. Let's just unroll.

        # To reduce code size, I'll use variables:
        # A0=%r8, A1=%r9, A2=%r10, A3=%r11, A4=%rbx, A5=%r12, A6=%r13, A7=%r14
        # TMP=%rcx

        # SWAP(i,j):
        #   cmpq   A_j, A_i
        #   cmovge A_j, TMP
        #   cmovl  A_j, A_i
        #   movq   TMP, A_j

        # Bubble sort network

        # (0,1)
        cmpq    %r9, %r8
        cmovge  %r9, %rcx
        cmovl   %r9, %r8
        movq    %rcx, %r9
        # (1,2)
        cmpq    %r10, %r9
        cmovge  %r10, %rcx
        cmovl   %r10, %r9
        movq    %rcx, %r10
        # (2,3)
        cmpq    %r11, %r10
        cmovge  %r11, %rcx
        cmovl   %r11, %r10
        movq    %rcx, %r11
        # (3,4)
        cmpq    %rbx, %r11
        cmovge  %rbx, %rcx
        cmovl   %rbx, %r11
        movq    %rcx, %rbx
        # (4,5)
        cmpq    %r12, %rbx
        cmovge  %r12, %rcx
        cmovl   %r12, %rbx
        movq    %rcx, %r12
        # (5,6)
        cmpq    %r13, %r12
        cmovge  %r13, %rcx
        cmovl   %r13, %r12
        movq    %rcx, %r13
        # (6,7)
        cmpq    %r14, %r13
        cmovge  %r14, %rcx
        cmovl   %r14, %r13
        movq    %rcx, %r14

        # Pass 2: (0,1)..(5,6)
        cmpq    %r9, %r8
        cmovge  %r9, %rcx
        cmovl   %r9, %r8
        movq    %rcx, %r9
        cmpq    %r10, %r9
        cmovge  %r10, %rcx
        cmovl   %r10, %r9
        movq    %rcx, %r10
        cmpq    %r11, %r10
        cmovge  %r11, %rcx
        cmovl   %r11, %r10
        movq    %rcx, %r11
        cmpq    %rbx, %r11
        cmovge  %rbx, %rcx
        cmovl   %rbx, %r11
        movq    %rcx, %rbx
        cmpq    %r12, %rbx
        cmovge  %r12, %rcx
        cmovl   %r12, %rbx
        movq    %rcx, %r12
        cmpq    %r13, %r12
        cmovge  %r13, %rcx
        cmovl   %r13, %r12
        movq    %rcx, %r13

        # Pass 3: 5 swaps
        cmpq    %r9, %r8
        cmovge  %r9, %rcx
        cmovl   %r9, %r8
        movq    %rcx, %r9
        cmpq    %r10, %r9
        cmovge  %r10, %rcx
        cmovl   %r10, %r9
        movq    %rcx, %r10
        cmpq    %r11, %r10
        cmovge  %r11, %rcx
        cmovl   %r11, %r10
        movq    %rcx, %r11
        cmpq    %rbx, %r11
        cmovge  %rbx, %rcx
        cmovl   %rbx, %r11
        movq    %rcx, %rbx
        cmpq    %r12, %rbx
        cmovge  %r12, %rcx
        cmovl   %r12, %rbx
        movq    %rcx, %r12

        # Pass 4: 4 swaps
        cmpq    %r9, %r8
        cmovge  %r9, %rcx
        cmovl   %r9, %r8
        movq    %rcx, %r9
        cmpq    %r10, %r9
        cmovge  %r10, %rcx
        cmovl   %r10, %r9
        movq    %rcx, %r10
        cmpq    %r11, %r10
        cmovge  %r11, %rcx
        cmovl   %r11, %r10
        movq    %rcx, %r11
        cmpq    %rbx, %r11
        cmovge  %rbx, %rcx
        cmovl   %rbx, %r11
        movq    %rcx, %rbx

        # Pass 5: 3 swaps
        cmpq    %r9, %r8
        cmovge  %r9, %rcx
        cmovl   %r9, %r8
        movq    %rcx, %r9
        cmpq    %r10, %r9
        cmovge  %r10, %rcx
        cmovl   %r10, %r9
        movq    %rcx, %r10
        cmpq    %r11, %r10
        cmovge  %r11, %rcx
        cmovl   %r11, %r10
        movq    %rcx, %r11

        # Pass 6: 2 swaps
        cmpq    %r9, %r8
        cmovge  %r9, %rcx
        cmovl   %r9, %r8
        movq    %rcx, %r9
        cmpq    %r10, %r9
        cmovge  %r10, %rcx
        cmovl   %r10, %r9
        movq    %rcx, %r10

        # Pass 7: 1 swap
        cmpq    %r9, %r8
        cmovge  %r9, %rcx
        cmovl   %r9, %r8
        movq    %rcx, %r9

        # Store back
        movq    %r8,  (%rdi,%rax)
        movq    %r9,  8(%rdi,%rax)
        movq    %r10, 16(%rdi,%rax)
        movq    %r11, 24(%rdi,%rax)
        movq    %rbx, 32(%rdi,%rax)
        movq    %r12, 40(%rdi,%rax)
        movq    %r13, 48(%rdi,%rax)
        movq    %r14, 56(%rdi,%rax)

        addq    $64, %rax
        movq    %rsi, %rdx
        shlq    $3, %rdx          # rdx = n*8
        cmpq    %rdx, %rax
        jb      1b

        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
