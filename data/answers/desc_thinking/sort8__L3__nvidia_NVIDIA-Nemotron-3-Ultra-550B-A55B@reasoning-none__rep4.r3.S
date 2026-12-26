.section .text
.global sort8
.type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements of 'a' into ascending order, in place.
# n is a positive multiple of 8.
# System V AMD64 ABI: n in RDI, a in RSI.
# Uses scalar sorting network with caller-saved registers only.
# Clobbers: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11, RFLAGS.
# Preserves: RBX, RBP, R12-R15 (callee-saved registers).

sort8:
    # Save callee-saved register RBX (used for base pointer)
    pushq   %rbx
    
    # Move arguments to caller-saved registers
    movq    %rdi, %rcx        # RCX = n (element count)
    movq    %rsi, %rbx        # RBX = a (base pointer, callee-saved)
    
    # Compute number of groups: n / 8
    shrq    $3, %rcx          # RCX = group count
    testq   %rcx, %rcx
    jz      .Ldone            # if n==0, nothing to do

.Lgroup_loop:
    # Load 8 elements into caller-saved registers
    # Caller-saved GPRs available: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11 (9 total)
    # We use RAX,R10 for data[0..7], R11 as temp, RCX holds loop counter
    # But RCX is loop counter, so we need to load data first, then use RCX for counter
    # Actually, load data using registers that don't conflict with loop counter
    # We'll load into: RAX, RDX, RSI, RDI, R8, R9, R10, R11 (8 regs)
    # Keep RCX as loop counter.
    
    movq    (%rbx), %rax          # a[0]
    movq    8(%rbx), %rdx         # a[1]
    movq    16(%rbx), %rsi        # a[2]
    movq    24(%rbx), %rdi        # a[3]
    movq    32(%rbx), %r8         # a[4]
    movq    40(%rbx), %r9         # a[5]
    movq    48(%rbx), %r10        # a[6]
    movq    56(%rbx), %r11        # a[7]
    # Now data in: RAX(0), RDX(1), RSI(2), RDI(3), R8(4), R9(5), R10(6), R11(7)
    # No free register for temp! Need a temp for CMOV swaps.
    # Use stack for temp? Or reuse a register after its value is copied.
    # Better: use one register as temp by doing swaps sequentially.
    # We can use a memory location on stack for temp, but that's slow.
    # Alternative: use XMM register as temp? But we want to avoid SSE for simplicity.
    # Actually we have 9 caller-saved regs: RAX,RCX,RDX,RSI,RDI,R8,R9,R10,R11.
    # RCX is loop counter. So 8 left for data. Need 9th for temp.
    # Solution: save loop counter to stack or another register temporarily?
    # Or use RBX? But RBX is callee-saved, we already saved it. We can use RBX as temp!
    # RBX holds base pointer, but we only need it for load/store. We can reload from stack or keep in R12?
    # Simpler: push RCX (loop counter) to stack, use RCX as temp, then pop.
    # But that's overhead per group.
    # Better: use R12 (callee-saved) as temp? But we'd need to save/restore it.
    # Let's use the stack for a single temp variable. Allocate 8 bytes on stack.
    # But we already pushed RBX. We can use the space above RBX.
    # Actually, we can use a register that holds a value already copied.
    # Look at sorting network: many compare-swaps. We can do:
    #   cmp A, B
    #   mov A, Temp
    #   cmovg B, A
    #   cmovg Temp, B
    # We need Temp register. We can use one of the data registers that is not involved in current swap.
    # Since swaps are independent in pairs, we can use a third register.
    # For example, when swapping (0,1), we can use RSI (holds 2) as temp.
    # But RSI is used later. However, we can overwrite it because we haven't used it yet? No, it holds a[2].
    # We need to preserve all 8 values until sorted.
    # So we need a 9th register.
    # Let's use R12 as temp. Save R12 at start, restore at end. Only one extra push/pop.
    # That's acceptable.

    # Revised plan: push R12, use R12 as temp register for swaps.
    # But we already pushed RBX. We'll push R12 too.

    # However, the previous code didn't push R12 and tried to use R11 as temp but R11 held data.
    # Let's restructure: use R12 as temp. Save R12 at function entry.
    
    # Actually, let's rewrite the function with proper register allocation.
    # We'll push RBX and R12 at start.
    # Use RBX as base pointer, R12 as temp for swaps.
    # Data in: RAX, RCX, RDX, RSI, RDI, R8, R9, R10 (8 registers)
    # Loop counter in R11? Or keep in RCX and use RCX for data? 
    # Let's put loop counter in R11 (caller-saved).
    # So: R11 = group count.
    # Data: RAX(0), RCX(1), RDX(2), RSI(3), RDI(4), R8(5), R9(6), R10(7)
    # Temp: R12 (callee-saved, saved/restored)
    # Base: RBX (callee-saved, saved/restored)
    
    # This is clean. Let's implement that.

    # But we are already in the middle of the function. Let's restart the function body.
    # We'll output the complete corrected function.

# Complete corrected implementation:

.section .text
.global sort8
.type sort8, @function

sort8:
    # Prologue: save callee-saved registers RBX (base) and R12 (temp)
    pushq   %rbx
    pushq   %r12
    
    # Arguments: n in RDI, a in RSI
    movq    %rdi, %r11        # R11 = group counter (n/8)
    movq    %rsi, %rbx        # RBX = base pointer
    shrq    $3, %r11          # R11 = n/8
    testq   %r11, %r11
    jz      .Ldone            # if zero groups, exit

.Lgroup_loop:
    # Load 8 elements into caller-saved registers
    movq    (%rbx), %rax          # a[0]
    movq    8(%rbx), %rcx         # a[1]
    movq    16(%rbx), %rdx        # a[2]
    movq    24(%rbx), %rsi        # a[3]
    movq    32(%rbx), %rdi        # a[4]
    movq    40(%rbx), %r8         # a[5]
    movq    48(%rbx), %r9         # a[6]
    movq    56(%rbx), %r10        # a[7]
    # R12 is free for temp

    # Sorting network for 8 elements (0..7 in RAX,RCX,RDX,RSI,RDI,R8,R9,R10)
    # Compare-swap macro using R12 as temp:
    #   cmpq REG_B, REG_A
    #   movq REG_A, %r12
    #   cmovg REG_B, REG_A
    #   cmovg %r12, REG_B

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rcx, %rax
    movq    %rax, %r12
    cmovg   %rcx, %rax
    cmovg   %r12, %rcx
    cmpq    %rsi, %rdx
    movq    %rdx, %r12
    cmovg   %rsi, %rdx
    cmovg   %r12, %rsi
    cmpq    %r8, %rdi
    movq    %rdi, %r12
    cmovg   %r8, %rdi
    cmovg   %r12, %r8
    cmpq    %r10, %r9
    movq    %r9, %r12
    cmovg   %r10, %r9
    cmovg   %r12, %r10

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rdx, %rax
    movq    %rax, %r12
    cmovg   %rdx, %rax
    cmovg   %r12, %rdx
    cmpq    %rsi, %rcx
    movq    %rcx, %r12
    cmovg   %rsi, %rcx
    cmovg   %r12, %rsi
    cmpq    %r9, %rdi
    movq    %rdi, %r12
    cmovg   %r9, %rdi
    cmovg   %r12, %r9
    cmpq    %r10, %r8
    movq    %r8, %r12
    cmovg   %r10, %r8
    cmovg   %r12, %r10

    # Step 3: (1,2), (5,6)
    cmpq    %rdx, %rcx
    movq    %rcx, %r12
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx
    cmpq    %r9, %r8
    movq    %r8, %r12
    cmovg   %r9, %r8
    cmovg   %r12, %r9

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rdi, %rax
    movq    %rax, %r12
    cmovg   %rdi, %rax
    cmovg   %r12, %rdi
    cmpq    %r8, %rcx
    movq    %rcx, %r12
    cmovg   %r8, %rcx
    cmovg   %r12, %r8
    cmpq    %r9, %rdx
    movq    %rdx, %r12
    cmovg   %r9, %rdx
    cmovg   %r12, %r9
    cmpq    %r10, %rsi
    movq    %rsi, %r12
    cmovg   %r10, %rsi
    cmovg   %r12, %r10

    # Step 5: (2,4), (3,5)
    cmpq    %rdi, %rdx
    movq    %rdx, %r12
    cmovg   %rdi, %rdx
    cmovg   %r12, %rdi
    cmpq    %r8, %rsi
    movq    %rsi, %r12
    cmovg   %r8, %rsi
    cmovg   %r12, %r8

    # Step 6: (1,2), (3,4), (5,6)
    cmpq    %rdx, %rcx
    movq    %rcx, %r12
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx
    cmpq    %rdi, %rsi
    movq    %rsi, %r12
    cmovg   %rdi, %rsi
    cmovg   %r12, %rdi
    cmpq    %r8, %r9
    movq    %r9, %r12
    cmovg   %r8, %r9
    cmovg   %r12, %r8

    # Step 7: (2,3), (4,5)
    cmpq    %rsi, %rdx
    movq    %rdx, %r12
    cmovg   %rsi, %rdx
    cmovg   %r12, %rsi
    cmpq    %r8, %rdi
    movq    %rdi, %r12
    cmovg   %r8, %rdi
    cmovg   %r12, %r8

    # Step 8: (3,4)
    cmpq    %rdi, %rsi
    movq    %rsi, %r12
    cmovg   %rdi, %rsi
    cmovg   %r12, %rdi

    # Store sorted values back to memory
    movq    %rax, (%rbx)
    movq    %rcx, 8(%rbx)
    movq    %rdx, 16(%rbx)
    movq    %rsi, 24(%rbx)
    movq    %rdi, 32(%rbx)
    movq    %r8, 40(%rbx)
    movq    %r9, 48(%rbx)
    movq    %r10, 56(%rbx)

    # Next group
    addq    $64, %rbx
    decq    %r11
    jnz     .Lgroup_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8
