    .globl popcount
    .text
    .p2align 4
popcount:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = a (unsigned long *)
    # rdx = counts (long *)

    # Use only caller-saved registers to avoid needing to save/restore anything.
    # rax, rcx, r8-r11 are all caller-saved (scratch).

    # Load constants
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    testq %rdi, %rdi
    je  .done

.loop:
    movq (%rsi), %rax

    # Step 1: v = v - ((v >> 1) & 0x5555...)
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq %rax, %rcx
    andq %r9, %rax
    shrq $2, %rcx
    andq %r9, %rcx
    addq %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F...
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # Step 4: v = (v * 0x0101...) >> 56
    # mulq clobbers rdx and rax, so use rdx as the counts pointer.
    # We need to store the result, so let's save counts pointer in a caller-saved reg.
    # Actually, mulq uses rax*rmul -> rdx:rax. So rdx gets clobbered.
    # We need to keep the counts pointer. Let's use r11 for the multiplier and 
    # keep counts in rdx, but mulq will overwrite rdx.
    # Solution: swap the roles. Use r11 for multiplier, and do the multiply 
    # differently, or save the counts pointer elsewhere.
    # Let's just save the counts pointer in a register that won't be clobbered.
    # All of rax, rcx, rdx, rsi, rdi, r8-r11 are caller-saved.
    # rsi is the input pointer, rdi is the count, r8-r11 are constants.
    # We can use r11 as the multiplier, and do the multiply, then store.
    # But mulq %r11 clobbers rdx. We need the counts pointer in rdx.
    # Idea: store the counts pointer in r10? No, r10 is a constant.
    # Let's reorganize: use 4 constants in r8, r9, r10, r11.
    # For the multiply, we need rax * constant -> rdx:rax.
    # We can move the counts pointer to a register, do the multiply, then 
    # restore or just use another register.
    
    # Actually, let's just save the counts pointer in rcx or reorganize.
    # Better idea: do the multiply, the result is in rax (low 64 bits), and 
    # we only need rax (the high part in rdx is discarded since we shift right 
    # by 56, so the result fits in 8 bits which are in the top byte of rax).
    # Wait: v * 0x0101010101010101, the result is 128 bits in rdx:rax.
    # We shift rax right by 56, so we only care about rax.
    # So rdx gets clobbered but we don't need its old value AFTER the multiply.
    # But we need the counts pointer to STORE the result.
    # So we must save the counts pointer before the multiply.
    
    # Let's use this approach:
    # - Keep counts pointer in rdx
    # - Before mulq, save rdx to a caller-saved register that's free
    # But all caller-saved regs are used: rax (value), rcx (temp), rsi (a ptr), 
    # rdi (count), r8-r11 (constants).
    # We can move a constant to rax temporarily? No.
    
    # Simplest fix: don't use rdx for the counts pointer in the loop body.
    # Instead, use r11 for the multiplier, and keep the counts pointer in rdx.
    # Before the multiply, save rdx to a register, do the multiply, then restore.
    # But we're short on registers.
    
    # Alternative: use a different bit-counting approach that doesn't need multiply.
    # Or: compute the sum of bytes in the 8 bytes after step 3.
    # After step 3, rax has 8 nibbles (4-bit counts) for each byte position.
    # We can sum the 8 nibbles to get the total.
    
    # Let me use the byte-sum approach instead:
    # After step 3, rax = (v * 0x0101...) >> 56 is equivalent to summing 
    # the 8 nibble fields. But without multiply, we can do:
    # rax = (rax & 0xFF00000000000000) | ... no, that's not right.
    
    # Actually, the simplest fix: save the counts pointer in a register 
    # that we can free up. Let's move one constant to memory or reorganize.
    
    # New plan: use only 3 constants in registers (r8, r9, r10), and use 
    # an immediate for the multiply factor if possible. But movabs is needed 
    # for 64-bit immediates.
    
    # Let me just save rdx before the multiply and restore it after.
    # I'll use rcx as a temporary for saving the counts pointer.
    
    movq %rdx, %rcx       # Save counts pointer in rcx
    mulq %r11             # rax = (rax * 0x0101...) & 0xFFFFFFFFFFFFFFFF (low 64 bits)
    shrq $56, %rax
    movq %rcx, %rdx       # Restore counts pointer (not needed, but clean)
    
    # Store result
    movq %rax, (%rdx)

    # Advance
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi

    testq %rdi, %rdi
    jne .loop

.done:
    ret
