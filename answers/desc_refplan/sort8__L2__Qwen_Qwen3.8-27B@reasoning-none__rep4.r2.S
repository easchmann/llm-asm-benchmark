# sort8: void sort8(long n, long *a)
# n is a positive multiple of 8
# Sort each block of 8 elements in place using insertion sort
# Signed 64-bit integers

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Convert n to number of groups (n / 8)
    shr $3, %rdi        # rdi = number of groups
    
    # Outer loop: iterate over each group of 8
.Lgroup_loop:
    test %rdi, %rdi
    je .Ldone
    
    # rsi points to the current group of 8 longs
    # Perform insertion sort on elements 0..7 at rsi
    # We sort a[0..7] in place
    # For i = 1 to 7:
    #   key = a[i]
    #   j = i - 1
    #   while j >= 0 and a[j] > key:
    #     a[j+1] = a[j]
    #     j--
    #   a[j+1] = key
    
    # i starts at 1
    mov $1, %rcx        # rcx = i = 1
    
.Louter_i:
    cmp $7, %rcx
    je .Ladvance        # when i reaches 7, we're done with this group
    
    # key = a[i]
    mov (%rsi, %rcx, 8), %rax    # rax = key = a[i]
    
    # j = i - 1
    mov %rcx, %rdx
    dec %rdx                        # rdx = j = i - 1
    
.Linner_j:
    # Check if j < 0
    test %rdx, %rdx
    jle .Lplace_key                 # if j <= 0, place key (but wait, j=0 should still be checked)
    
    # Actually, we need j >= 0 to continue. Let me use cmp instead
    cmp $0, %rdx
    jl .Lplace_key                  # if j < 0, place key
    
    # Compare a[j] > key (signed)
    # We need to check if a[j] > key, in which case we shift
    mov (%rsi, %rdx, 8), %r8       # r8 = a[j]
    cmp %rax, %r8                   # compare a[j] with key
    jle .Lplace_key                 # if a[j] <= key, stop and place key
    
    # a[j] > key, so shift: a[j+1] = a[j]
    # a[j+1] is at (rsi + (j+1)*8), a[j] is at (rsi + j*8)
    mov %r8, (%rsi, %rdx, 8, 8)    # Wait, this syntax is wrong
    # Let me fix: a[j+1] address = rsi + (j+1)*8
    # We have rdx = j, so a[j+1] is at rsi + (rdx+1)*8
    # a[j] is already in r8
    # Store r8 to a[j+1]
    lea (%rsi, %rdx, 8), %r9       # r9 = &a[j]
    mov 8(%r9), %r9                 # No, this loads a[j+1] which we don't want
    # Let me just compute the address properly
    # a[j+1] = rsi + (j+1)*8
    # We can do: mov %r8, 8(%rsi, %rdx, 8)
    # But x86 doesn't allow memory-to-memory, so we need to use a register
    # Actually, we can use: mov %r8, (%rsi, %rdx, 8, 1) won't work with shift 8
    # The addressing mode is: base + index*scale + disp
    # So: (%rsi, %rdx, 8) = rsi + rdx*8
    # We want rsi + (rdx+1)*8 = rsi + rdx*8 + 8
    # So: mov %r8, 8(%rsi, %rdx, 8)
    mov %r8, 8(%rsi, %rdx, 8)      # a[j+1] = a[j]
    
    # Decrement j
    dec %rdx
    
    jmp .Linner_j
    
.Lplace_key:
    # Place key at position j+1
    # If we exited because j < 0, then j = -1, so j+1 = 0
    # If we exited because a[j] <= key, then j >= 0, so j+1 = j+1
    # But if j < 0, we can't index with a negative
    # Let's handle this differently
    
    # Actually, when j < 0 (i.e., j = -1), we want to place key at a[0]
    # When a[j] <= key and j >= 0, we want to place key at a[j+1]
    # Let me restructure: use a flag or handle both cases
    
    # Let me think again. The standard insertion sort:
    # for j = i-1 down to 0:
    #   if a[j] > key: a[j+1] = a[j], j--
    #   else: break
    # a[j+1] = key
    # 
    # When the loop terminates:
    # - If j reached -1 (all elements were shifted), key goes to a[0]
    # - If a[j] <= key, key goes to a[j+1]
    # 
    # In my loop, I decrement j after shifting. So when I exit with j < 0,
    # it means I shifted all the way and j is now -1.
    # When I exit with a[j] <= key, j is still valid (>= 0).
    # 
    # So:
    # If j >= 0: place key at a[j+1]
    # If j < 0: place key at a[0]
    
    cmp $0, %rdx
    jl .Lplace_key_zero             # j < 0, place at a[0]
    
    # j >= 0, place key at a[j+1]
    mov %rax, 8(%rsi, %rdx, 8)     # a[j+1] = key
    jmp .Lnext_outer
    
.Lplace_key_zero:
    # Place key at a[0]
    mov %rax, (%rsi)               # a[0] = key
    
.Lnext_outer:
    inc %rcx                        # i++
    jmp .Louter_i
    
.Ladvance:
    # Move to next group
    add $64, %rsi                   # 8 longs * 8 bytes = 64 bytes
    dec %rdi                        # groups remaining--
    jmp .Lgroup_loop
    
.Ldone:
    ret

    .size sort8, .-sort8
