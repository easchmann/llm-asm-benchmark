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
    shr $3, rdi        # rdi = number of groups
    
    # Outer loop: iterate over each group of 8
.Lgroup_loop:
    test rdi, rdi
    je .Ldone
    
    # rsi points to the current group of 8 longs
    # Perform insertion sort on elements 0..7 at rsi
    
    # i = 1 (second element)
    # We'll use:
    # rcx = outer loop index i (1 to 7)
    # rax = key element
    # rdx = inner loop index j
    # r8 = temporary for loading/storing
    
    # i = 1
    mov $1, %rcx
    
.Louter_loop:
    cmp $7, %rcx
    je .Lnext_group
    
    # key = a[i] where a is at rsi
    mov (%rsi, %rcx, 8), %rax    # key = a[i]
    
    # j = i - 1
    dec %rcx                      # rcx = i - 1 = j
    mov %rcx, %rdx                # rdx = j
    
.Linner_loop:
    # Check if j >= 0
    # Since j starts at i-1 and i >= 1, j >= 0 initially
    # But j can become -1, so we need to check
    # We use: while j >= 0 AND a[j] > key
    test %rdx, %rdx
    js .Lshift_done               # if j < 0, stop (j was signed)
    
    # Compare a[j] > key (signed)
    cmp %rax, (%rsi, %rdx, 8)     # compare a[j] with key
    jle .Lshift_done              # if a[j] <= key, stop
    
    # a[j+1] = a[j]
    inc %rdx                      # rdx = j + 1
    mov (%rsi, %rcx, 8), %r8     # a[j+1] = a[j] ... wait, we need to be careful
    
    # Actually: a[j+1] = a[j]
    # rdx was j, now rdx = j+1
    # We want a[rdx] = a[rdx-1]
    # So: a[j+1] = a[j] means a[rdx] = a[rdx-1]
    # But we already have j in rcx... let me restructure
    
    # Let me redo this more carefully.
    # In the inner loop, rdx = j
    # We want to shift a[j] to a[j+1]
    # a[j+1] is at rsi + (j+1)*8
    # a[j] is at rsi + j*8
    
    # So: mov (%rsi, %rdx, 8), %r8  # r8 = a[j]
    #     inc %rdx                   # rdx = j+1
    #     mov %r8, (%rsi, %rdx, 8)   # a[j+1] = a[j]
    #     dec %rdx                   # rdx = j again? No, we need to continue with j-1
    
    # Let me use a cleaner approach:
    # Keep j in rdx
    # If a[j] > key:
    #   a[j+1] = a[j]
    #   j = j - 1
    #   continue
    # Else:
    #   a[j+1] = key
    #   break
    
    # a[j+1] = a[j]
    lea 1, %rdx                   # rdx = j + 1
    mov (%rsi, %rdx, 8), %r8     # r8 = a[j+1]... no wait
    
    # I'm overcomplicating. Let me restart the inner loop logic.
    
    # Actually, the previous code already has issues. Let me rewrite cleanly.
    
    jmp .Linner_loop_restart
    
.Lshift_done:
    # Place key at position j+1
    # j is in rdx (which may have been modified)
    # Actually we need to track j properly. Let me just write the whole thing cleanly.
    
    # I'll restart with a cleaner implementation below.
    
    .previous

# Let me write a clean implementation from scratch:

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    shr $3, %rdi              # rdi = n/8 (number of groups)
    
.Lgroup_loop:
    test %rdi, %rdi
    je .Ldone
    
    # rsi points to current group
    # Insertion sort on 8 elements
    
    # i from 1 to 7
    mov $1, %rcx              # i
    
.Louter_i:
    cmp $7, %rcx
    je .Ladvance
    
    # key = a[i]
    mov (%rsi, %rcx, 8), %rax  # rax = key = a[i]
    mov %rcx, %rdx             # rdx = j = i - 1 ... wait, j should start at i-1
    dec %rdx                   # rdx = i - 1 = j
    
.Linner_j:
    # If j < 0, break
    test %rdx, %rdx
    js .Lplace_key
    
    # If a[j] <= key, break
    cmp %rax, (%rsi, %rdx, 8)   # compare a[j] with key
    jle .Lplace_key
    
    # a[j+1] = a[j]
    inc %rdx                   # rdx = j + 1
    mov (%rsi, %rdx, 8), %r8   # r8 = a[j+1] ... no, we need a[j]
    
    # Wait: a[j+1] = a[j]
    # a[j] is at rsi + j*8, which is rsi + (rdx-1)*8
    # Let me use: mov -8(%rsi, %rdx, 8), %r8  # r8 = a[j] since rdx = j+1
    # Hmm, or just: since we just did inc %rdx, rdx = j+1
    # a[j] = a[rdx-1] is at (rdx-1)*8 offset
    # So: mov -8(%rsi, %rdx, 8), %r8
    # Then: mov %r8, (%rsi, %rdx, 8)
    
    mov -8(%rsi, %rdx, 8), %r8
    mov %r8, (%rsi, %rdx, 8)
    
    dec %rdx                   # rdx = j again (for next iteration)
    jmp .Linner_j
    
.Lplace_key:
    # a[j+1] = key
    # rdx = j, so j+1 is rdx+1
    # But if j was decremented to -1, j+1 = 0
    inc %rdx                   # rdx = j + 1
    mov %rax, (%rsi, %rdx, 8)
    
    inc %rcx                   # i++
    jmp .Louter_i
    
.Ladvance:
    # Move to next group
    add $64, %rsi              # 8 longs * 8 bytes = 64 bytes
    dec %rdi                   # groups remaining--
    jmp .Lgroup_loop
    
.Ldone:
    ret

    .size sort8, .-sort8
