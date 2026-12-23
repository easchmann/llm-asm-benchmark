    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx
    
    # Save callee-saved regs
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %r12      # r12 = n
    mov     %rsi, %r13      # r13 = sorted base
    mov     %rdx, %r14      # r14 = remaining q
    mov     %rcx, %r15      # r15 = keys pointer
    mov     %r8, %rbx       # rbx = idx pointer
    
    test    %r14, %r14
    jz      .Ldone
    
.Louter_loop:
    # Load key
    mov     (%r15), %r11    # r11 = key
    add     $8, %r15        # keys++
    
    # Binary search for lower_bound
    xor     %rax, %rax      # rax = low = 0
    mov     %r12, %rcx      # rcx = high = n
    
.Lbs_loop:
    cmp     %rcx, %rax
    jge     .Lbs_done
    
    # mid = (low + high) / 2
    mov     %rax, %r10      # r10 = low + high
    add     %rcx, %r10
    shr     $1, %r10        # r10 = mid
    
    # sorted[mid]
    mov     (%r13,%r10,8), %r9  # r9 = sorted[mid]
    
    # if sorted[mid] < key => low = mid+1
    # else => high = mid
    cmp     %r11, %r9
    jl      .Lbs_go_high
    
    # sorted[mid] >= key
    mov     %r10, %rcx      # high = mid
    jmp     .Lbs_loop
    
.Lbs_go_high:
    add     $1, %r10
    mov     %r10, %rax      # low = mid + 1
    jmp     .Lbs_loop
    
.Lbs_done:
    # rax = result
    mov     %rax, (%rbx)    # *idx = result
    add     $8, %rbx        # idx++
    
    dec     %r14
    jnz     .Louter_loop
    
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    
    .size lower_bound, .-lower_bound
