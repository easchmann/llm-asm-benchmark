.globl lu

lu:
    # rdi = n
    # rsi = A (double*)
    # rdx = ipiv (long*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    test %rdi, %rdi
    jle .Lreturn_success
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = A
    mov %rdx, %r14      # r14 = ipiv
    
    xor %r15, %r15      # r15 = k
    
.Lk_loop:
    cmp %r15, %r12
    jge .Lreturn_success
    
    # Find pivot row with max |A[i,k]| for i in [k, n)
    mov %r15, %r8       # r8 = p (pivot row, start with k)
    
    # max_val = |A[k,k]|
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax
    lea (%r13, %rax, 8), %r11
    movsd (%r11), %xmm0
    call .Lget_abs
    movsd %xmm0, %xmm1
    
    # Search from k+1 to n-1
    mov %r15, %r10
    inc %r10
    
.Lpivot_loop:
    cmp %r10, %r12
    jge .Lpivot_done
    
    mov %r10, %rax
    imul %r12, %rax
    add %r15, %rax
    lea (%r13, %rax, 8), %r11
    movsd (%r11), %xmm0
    call .Lget_abs
    
    comisd %xmm0, %xmm1
    jb .Lpivot_update
    jmp .Lpivot_skip
    
.Lpivot_update:
    movsd %xmm0, %xmm1
    mov %r10, %r8
    
.Lpivot_skip:
    inc %r10
    jmp .Lpivot_loop
    
.Lpivot_done:
    # Check if max element is zero
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    je .Lzero_found
    
    mov %r8, (%r14, %r15, 8)  # ipiv[k] = p
    
    # Swap rows k and p
    cmp %r15, %r8
    je .Lswap_done
    
    mov %r15, %r9
    
.Lswap_loop:
    cmp %r9, %r12
    jge .Lswap_done
    
    mov %r15, %rax
    imul %r12, %rax
    add %r9, %rax
    lea (%r13, %rax, 8), %r10
    
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    lea (%r13, %rax, 8), %r11
    
    movsd (%r10), %xmm0
    movsd (%r11), %xmm3
    movsd %xmm3, (%r10)
    movsd %xmm0, (%r11)
    
    inc %r9
    jmp .Lswap_loop
    
.Lswap_done:
    # Load A[k,k] for division
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # Elimination: process rows i = k+1 to n-1
    mov %r15, %r10
    inc %r10
    
.Lelim_i_loop:
    cmp %r10, %r12
    jge .Lk_next
    
    # Divide A[i,k] by A[k,k]
    mov %r10, %rax
    imul %r12, %rax
    add %r15, %rax
    lea (%r13, %rax, 8), %r9
    
    movsd (%r9), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r9)
    movsd %xmm0, %xmm4    # Save L[i,k]
    
    # Update A[i,j] -= A[i,k] * A[k,j] for j = k+1 to n-1
    mov %r15, %r11
    inc %r11
    
.Lelim_j_loop:
    cmp %r11, %r12
    jge .Lelim_i_next
    
    # A[k,j]
    mov %r15, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13, %rax, 8), %rbx
    
    # A[i,j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13, %rax, 8), %rcx
    
    movsd (%rbx), %xmm0   # A[k,j]
    mulsd %xmm4, %xmm0    # A[k,j] * L[i,k]
    movsd (%rcx), %xmm3   # A[i,j]
    subsd %xmm0, %xmm3
    movsd %xmm3, (%rcx)
    
    inc %r11
    jmp .Lelim_j_loop
    
.Lelim_i_next:
    inc %r10
    jmp .Lelim_i_loop
    
.Lk_next:
    inc %r15
    jmp .Lk_loop
    
.Lzero_found:
    lea 1(%r15), %rax
    jmp .Lreturn
    
.Lreturn_success:
    xor %rax, %rax
    
.Lreturn:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lget_abs:
    # Input: xmm0 = value
    # Output: xmm0 = |value|
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lnegate
    ret
.Lnegate:
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
    ret
