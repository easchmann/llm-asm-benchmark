.globl lu
lu:
    // Arguments: rdi = n, rsi = A, rdx = ipiv
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r11          // r11 = n
    mov %rsi, %r12          // r12 = A
    mov %rdx, %r13          // r13 = ipiv
    xor %r8, %r8            // r8 = k
    xor %r14, %r14          // r14 = first_zero_k (0 if none)
    
    test %r11, %r11
    jle .Lreturn_zero
    
.Lk_loop:
    cmp %r8, %r11           // if k >= n
    jge .Lreturn_result
    
    // Find pivot: max |A[i*n + k]| for i >= k
    mov %r8, %r9            // r9 = i = k
    mov %r8, %r10           // r10 = max_i = k
    
    // Load initial max |A[k*n + k]|
    mov %r8, %rax
    imul %r11, %rax
    add %r8, %rax
    movsd (%r12,%rax,8), %xmm0
    andpd .Labs_mask(%rip), %xmm0
    
    inc %r9                 // Start search from i = k+1
    
.Lpivot_search:
    cmp %r11, %r9
    jge .Lpivot_found
    
    // Load A[i*n + k] and compute absolute value
    mov %r9, %rax
    imul %r11, %rax
    add %r8, %rax
    movsd (%r12,%rax,8), %xmm1
    andpd .Labs_mask(%rip), %xmm1
    
    // Compare with current max: jump if current element <= current max
    ucomisd %xmm1, %xmm0    // compare %xmm0 with %xmm1
    jbe .Lpivot_next        // jump if %xmm1 <= %xmm0 (not greater)
    
    // Update max
    mov %r9, %r10
    movapd %xmm1, %xmm0
    
.Lpivot_next:
    inc %r9
    jmp .Lpivot_search
    
.Lpivot_found:
    // Store ipiv[k] = max_i
    mov %r10, (%r13,%r8,8)
    
    // Check if pivot is zero
    mov %r10, %rax
    imul %r11, %rax
    add %r8, %rax
    movsd (%r12,%rax,8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lzero_pivot
    
    // Swap rows k and max_i if max_i != k
    cmp %r8, %r10
    je .Lno_swap
    
    xor %r9, %r9            // j = 0
.Lswap_loop:
    cmp %r11, %r9
    jge .Lno_swap
    
    mov %r8, %rax
    imul %r11, %rax
    add %r9, %rax
    lea (%r12,%rax,8), %rbx // &A[k*n + j]
    
    mov %r10, %rax
    imul %r11, %rax
    add %r9, %rax
    lea (%r12,%rax,8), %rcx // &A[max_i*n + j]
    
    movsd (%rbx), %xmm0
    movsd (%rcx), %xmm1
    movsd %xmm1, (%rbx)
    movsd %xmm0, (%rcx)
    
    inc %r9
    jmp .Lswap_loop
    
.Lno_swap:
    // Elimination: for i = k+1 to n-1
    mov %r8, %r9
    inc %r9
    
.Lelim_i_loop:
    cmp %r11, %r9
    jge .Lk_next
    
    // Load factor = A[i*n + k] / A[k*n + k]
    mov %r9, %rax
    imul %r11, %rax
    add %r8, %rax
    movsd (%r12,%rax,8), %xmm0
    
    mov %r8, %rax
    imul %r11, %rax
    add %r8, %rax
    movsd (%r12,%rax,8), %xmm1
    
    divsd %xmm1, %xmm0
    
    // Store factor back
    mov %r9, %rax
    imul %r11, %rax
    add %r8, %rax
    movsd %xmm0, (%r12,%rax,8)
    
    // Update row: for j = k+1 to n-1
    mov %r8, %r10
    inc %r10
    
.Lelim_j_loop:
    cmp %r11, %r10
    jge .Lelim_i_next
    
    // Load A[k*n + j]
    mov %r8, %rax
    imul %r11, %rax
    add %r10, %rax
    movsd (%r12,%rax,8), %xmm1
    
    // Compute factor * A[k*n + j]
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    
    // Load A[i*n + j]
    mov %r9, %rax
    imul %r11, %rax
    add %r10, %rax
    movsd (%r12,%rax,8), %xmm3
    
    // A[i*n + j] -= factor * A[k*n + j]
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r12,%rax,8)
    
    inc %r10
    jmp .Lelim_j_loop
    
.Lelim_i_next:
    inc %r9
    jmp .Lelim_i_loop
    
.Lzero_pivot:
    // Record first zero pivot if not already recorded
    test %r14, %r14
    jnz .Lk_next
    lea 1(%r8), %r14
    
.Lk_next:
    inc %r8
    jmp .Lk_loop
    
.Lreturn_result:
    mov %r14, %rax
    jmp .Lreturn
    
.Lreturn_zero:
    xor %rax, %rax
    
.Lreturn:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret

.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
