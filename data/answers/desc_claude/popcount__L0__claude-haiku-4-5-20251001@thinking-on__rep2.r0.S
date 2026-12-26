# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts

.globl popcount
popcount:
    xorq %rcx, %rcx           # i = 0
    
.loop:
    cmpq %rdi, %rcx           # if i >= n
    jge .done
    
    movq (%rsi,%rcx,8), %rax  # v = a[i]
    xorq %r8, %r8             # c = 0
    
.bit_count:
    testq %rax, %rax          # while (v)
    jz .store_count
    
    movq %rax, %r9
    decq %r9                  # r9 = v - 1
    andq %r9, %rax            # v &= v - 1
    incq %r8                  # c++
    jmp .bit_count
    
.store_count:
    movq %r8, (%rdx,%rcx,8)   # counts[i] = c
    incq %rcx
    jmp .loop
    
.done:
    ret
