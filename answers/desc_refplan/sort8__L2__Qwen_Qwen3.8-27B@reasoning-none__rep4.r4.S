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
    # i goes from 1 to 7
    # We need to process i = 1, 2, 3, 4, 5, 6, 7
    # Check if i > 7
    cmp $7, %rcx
    jg .Ladvance        # when i > 7, we're done with this group
    
    # key = a[i]
    mov (%rsi, %rcx, 8), %rax    # rax = key = a[i]
    
    # j = i - 1
    dec %rcx                        # rcx = j = i - 1
    
.Linner_j:
    # Check if j >= 0
    test %rcx, %rcx
    js .Lplace_key_zero             # if j < 0, place key at a[0]
    
    # Compare a[j] > key (signed)
    # a[j] is at rsi + j*8
    mov (%rsi, %rcx, 8), %r8       # r8 = a[j]
    # signed compare: if a[j] <= key, stop
    cmp %rax, %r8                   # r8 - rax
    jle .Lplace_key                 # if a[j] <= key, stop and place key at a[j+1]
    
    # a[j] > key, so shift: a[j+1] = a[j]
    # a[j+1] is at rsi + (j+1)*8
    # Since we're shifting right, we store a[j] at position j+1
    # rsi + (rcx+1)*8 = rsi + rcx*8 + 8
    mov %r8, 8(%rsi, %rcx, 8)      # a[j+1] = a[j]
    
    # Decrement j
    dec %rcx
    
    jmp .Linner_j
    
.Lplace_key_zero:
    # j < 0, place key at a[0]
    mov %rax, (%rsi)               # a[0] = key
    jmp .Lnext_outer
    
.Lplace_key:
    # j >= 0 and a[j] <= key, place key at a[j+1]
    # a[j+1] is at rsi + (j+1)*8
    mov %rax, 8(%rsi, %rcx, 8)     # a[j+1] = key
    
.Lnext_outer:
    # Restore i: i = j + 1 + 1 = (original i - 1) + 1 = original i
    # But we need to increment i for the next iteration
    # rcx currently holds j. We need to set i = j + 1 for the next loop, then i++ makes it j+2
    # Actually, let's just increment: the next i should be original_i + 1
    # Since rcx = j = original_i - 1, we need rcx = original_i + 1 for next iteration
    # So: rcx = rcx + 2
    add $2, %rcx                   # rcx = i + 1 for next iteration
    jmp .Louter_i
    
.Ladvance:
    # Move to next group
    add $64, %rsi                   # 8 longs * 8 bytes = 64 bytes
    dec %rdi                        # groups remaining--
    jmp .Lgroup_loop
    
.Ldone:
    ret

    .size sort8, .-sort8
