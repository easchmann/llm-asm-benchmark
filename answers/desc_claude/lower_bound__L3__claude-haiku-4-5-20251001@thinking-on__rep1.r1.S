.section .text
.globl lower_bound

lower_bound:
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9              # r9 = i (query index)
    
.Lquery_loop:
    cmpq %rdx, %r9             # if i >= q, done
    jge .Ldone
    
    movq (%rcx, %r9, 8), %r10   # r10 = keys[i]
    
    # Binary search for lower_bound of r10 in sorted[0..n-1]
    xorq %r11, %r11            # r11 = left = 0
    movq %rdi, %r12            # r12 = right = n
    
.Lbinary_loop:
    cmpq %r12, %r11            # while left < right
    jge .Lbinary_end
    
    movq %r11, %rax
    addq %r12, %rax
    shrq $1, %rax              # rax = mid = (left + right) / 2
    
    movq (%rsi, %rax, 8), %r13  # r13 = sorted[mid]
    
    cmpq %r10, %r13            # compare sorted[mid] with key
    jl .Lmove_left             # if sorted[mid] < key, move left
    
    movq %rax, %r12            # else right = mid
    jmp .Lbinary_loop
    
.Lmove_left:
    leaq 1(%rax), %r11         # left = mid + 1
    jmp .Lbinary_loop
    
.Lbinary_end:
    movq %r11, (%r8, %r9, 8)   # idx[i] = left
    incq %r9                   # i++
    jmp .Lquery_loop
    
.Ldone:
    popq %r13
    popq %r12
    ret
