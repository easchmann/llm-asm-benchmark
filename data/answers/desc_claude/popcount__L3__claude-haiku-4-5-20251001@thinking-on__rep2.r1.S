.section .text
.globl popcount

popcount:
    # rdi = n
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long output array)
    
    xor %rcx, %rcx              # i = 0
    
.loop:
    cmp %rcx, %rdi              # if (i >= n)
    jge .done                   #   return
    
    movq (%rsi, %rcx, 8), %rax  # rax = a[i]
    xor %r8, %r8                # count = 0
    
.bitcount:
    testq %rax, %rax            # if (rax == 0)
    jz .store                   #   go to store
    
    mov %rax, %r9               # r9 = rax
    decq %rax                   # rax = rax - 1
    andq %r9, %rax              # rax = rax & r9 (clears lowest set bit)
    incq %r8                    # count++
    jmp .bitcount               # continue
    
.store:
    movq %r8, (%rdx, %rcx, 8)   # counts[i] = count
    incq %rcx                   # i++
    jmp .loop                   # next iteration
    
.done:
    ret
