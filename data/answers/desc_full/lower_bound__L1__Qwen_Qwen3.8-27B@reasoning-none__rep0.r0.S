    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # System V ABI:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx
    
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx
    push    %r11
    push    %r10
    
    mov     %rsp, %rbp
    
    # Arguments to registers
    mov     %rdi, %r15      # n
    mov     %rsi, %r14      # sorted
    mov     %rdx, %r13      # q
    mov     %rcx, %r12      # keys
    mov     %r8,  %rbx      # idx
    
    xor     %r10, %r10      # t = 0
    
.query_loop:
    cmp     %r10, %r13
    jge     .done
    
    # key = keys[t]
    mov     (%r12, %r10, 8), %r9
    
    # Binary search for lower_bound of key in sorted[0..n-1]
    # Return smallest i in [0, n] such that sorted[i] >= key
    xor     %r11, %r11      # lo = 0
    mov     %r15, %rax      # hi = n
    
.bs_loop:
    cmp     %r11, %rax
    jge     .bs_result
    
    # mid = lo + (hi - lo) / 2
    mov     %rax, %rcx
    sub     %r11, %rcx
    shr     %rcx, 1
    add     %r11, %rcx      # %rcx = mid
    
    # smid = sorted[mid]
    mov     (%r14, %rcx, 8), %r8
    
    # If sorted[mid] >= key, set hi = mid
    # Else set lo = mid + 1
    # Compare: is sorted[mid] >= key?
    # Use cmp key, sorted[mid] -> computes sorted[mid] - key
    # If result >= 0, then sorted[mid] >= key
    cmp     %r9, %r8
    jge     .bs_set_hi
    
    # sorted[mid] < key, so lo = mid + 1
    mov     %rcx, %r11
    inc     %r11
    jmp     .bs_loop
    
.bs_set_hi:
    # sorted[mid] >= key, so hi = mid
    mov     %rcx, %rax
    jmp     .bs_loop
    
.bs_result:
    # %rax holds the answer (hi)
    mov     %rax, (%rbx, %r10, 8)
    
    inc     %r10
    jmp     .query_loop
    
.done:
    pop     %r10
    pop     %r11
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size lower_bound, .-lower_bound
