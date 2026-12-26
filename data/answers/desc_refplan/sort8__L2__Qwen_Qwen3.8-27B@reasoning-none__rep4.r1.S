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
    
    # i = 1 (second element)
    # We'll use:
    # rcx = outer loop index i (1 to 7)
    # rax = key element
    # rdx = inner loop index j
    
    # i = 1
    mov $1, %rcx
    
.Louter_i:
    cmp $7, %rcx
    je .Ladvance
    
    # key = a[i] where a is at rsi
    mov (%rsi, %rcx, 8), %rax    # rax = key = a[i]
    
    # j = i - 1
    mov %rcx, %rdx                # rdx = i
    dec %rdx                      # rdx = j = i - 1
    
.Linner_j:
    # Check if j < 0
    # Since rdx is signed, use cmp with 0 or test
    cmp $0, %rdx
    jl .Lplace_key
    
    # Compare a[j] > key (signed)
    cmp %rax, (%rsi, %rdx, 8)     # compare a[j] with key
    jle .Lplace_key               # if a[j] <= key, stop
    
    # a[j+1] = a[j]
    # a[j+1] is at rsi + (j+1)*8
    # a[j] is at rsi + j*8
    # We want: a[j+1] = a[j]
    # So: load a[j], store to a[j+1]
    mov (%rsi, %rdx, 8), %r8      # r8 = a[j]
    add $8, %rdx                  # rdx = j + 1
    mov %r8, (%rsi, %rdx, 8)      # a[j+1] = a[j]
    sub $16, %rdx                 # rdx = j - 1 (since we added 8 then subtract 16, net -8 in element count = -1)
    
    # Wait, that's wrong. Let me fix.
    # After add $8, %rdx, rdx points to j+1
    # We need j to become j-1 for next iteration
    # So: rdx = rdx - 2 (in element count), which is -16 bytes
    # But actually, we want to continue with j = j-1
    # Current rdx = j+1 (in element count)
    # We want rdx = j-1 = (j+1) - 2
    # So subtract 2 elements = 16 bytes
    # But I already did add $8, so rdx is at j+1
    # To get to j-1: subtract 2 elements = 16 bytes
    # So: sub $16, %rdx gives rdx = (j+1) - 2 = j - 1. Correct.
    
    jmp .Linner_j
    
.Lplace_key:
    # Place key at position j+1
    # rdx = j, so j+1 is rdx+1
    inc %rdx                   # rdx = j + 1
    mov %rax, (%rsi, %rdx, 8)  # a[j+1] = key
    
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
