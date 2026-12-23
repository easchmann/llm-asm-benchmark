.text
.globl popcount
.type popcount, @function

popcount:
    # System V calling convention:
    # rdi = n
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)
    
    # Save callee-saved registers we might use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n
    # rsi = a
    # rdx = counts
    
    # Use r12 = a pointer
    # Use r13 = counts pointer
    # Use r14 = remaining elements
    # Use rbx = loop counter or something
    
    mov %rsi, %r12      # r12 = a
    mov %rdx, %r13      # r13 = counts
    mov %rdi, %r14      # r14 = n
    
    test %rdi, %rdi
    jle .done
    
    # We'll process 4 elements at a time using AVX2 (256 bits = 4 x 64-bit)
    # Actually, let's think about this more carefully.
    # 
    # popcnt instruction can count bits in a 64-bit register.
    # We can use vmovdqu to load, but we need to be careful about alignment.
    # 
    # Strategy: 
    # - Use a main loop that processes 4 elements at a time
    # - Use scalar loop for the remainder
    #
    # For each 64-bit element, use the popcnt instruction.
    # 
    # Let's use a simpler approach: just loop through each element.
    # But we can vectorize by processing 4 elements at a time with AVX2.
    #
    # Actually, the simplest correct approach: loop n times, load each 64-bit, popcnt, store.
    # Let me just do that first, then optimize if needed.
    
    # Let's do a simple loop:
    # i from 0 to n-1:
    #   counts[i] = popcnt(a[i])
    
    # Use rbx as index
    mov $0, %rbx        # rbx = i
    
.popcnt_loop:
    # Load a[rbx]
    mov (%r12,%rbx,8), %rax
    
    # popcnt
    popcntq %rax, %rax
    
    # Store to counts[rbx]
    mov %rax, (%r13,%rbx,8)
    
    inc %rbx
    cmp %r14, %rbx
    jne .popcnt_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size popcount, .-popcount
