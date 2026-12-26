.text
.globl lower_bound

lower_bound:
    pushq %rbx
    pushq %r12
    
    xorq %r9, %r9              # query counter = 0
    
.Lquery_loop:
    cmpq %rdx, %r9             # if query_counter >= q
    jge .Ldone
    
    xorq %r10, %r10            # left = 0
    movq %rdi, %r11            # right = n
    movq (%rcx, %r9, 8), %rax  # key = keys[query_counter]
    
.Lbinary_search:
    cmpq %r11, %r10            # if left >= right
    jge .Lsearch_done
    
    movq %r10, %r12
    addq %r11, %r12            # r12 = left + right
    shrq $1, %r12              # mid = (left + right) / 2
    
    movq (%rsi, %r12, 8), %rbx # value = sorted[mid]
    cmpq %rax, %rbx            # compare value with key
    jge .Lupdate_right
    
    leaq 1(%r12), %r10         # left = mid + 1
    jmp .Lbinary_search
    
.Lupdate_right:
    movq %r12, %r11            # right = mid
    jmp .Lbinary_search
    
.Lsearch_done:
    movq %r10, (%r8, %r9, 8)   # idx[query_counter] = left
    incq %r9                   # query_counter++
    jmp .Lquery_loop
    
.Ldone:
    popq %r12
    popq %rbx
    ret
