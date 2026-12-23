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
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = A
    mov %rdx, %r14      # r14 = ipiv
    
    xor %r15, %r15      # r15 = k (current column)
    xor %rbx, %rbx      # rbx = first zero column (0 = none)
    
.Lk_loop:
    cmp %r15, %r12
    jge .Lreturn_result
    
    # Find pivot row with max |A[i,k]| for i in [k, n)
    mov %r15, %r8       # r8 = p (pivot row, start with k)
    
    # max_val = |A[k,k]|
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Compute |A[k,k]|
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lk_negate
    movsd %xmm0, %xmm1
    jmp .Lk_abs_done
.Lk_negate:
    movsd %xmm0, %xmm2
    xorpd %xmm0, %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm1
.Lk_abs_done:
    
    # Search from k+1 to n-1
    mov %r15, %r10
    inc %r10
    
.Lpivot_loop:
    cmp %r10, %r12
    jge .Lpivot_done
    
    # Load A[r10, r15]
    mov %r10, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Compute absolute value
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jb .Li_negate
    movsd %xmm0, %xmm3
    jmp .Li_abs_done
.Li_negate:
    movsd %xmm0, %xmm2
    xorpd %xmm0, %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm3
.Li_abs_done:
    
    # Compare |A[i,k]| with |A[p,k]|
    comisd %xmm3, %xmm1
    jae .Lpivot_skip     # if xmm1 >= xmm3, skip update
    
    # else, xmm1 < xmm3, so update
    movsd %xmm3, %xmm1
    mov %r10, %r8
    
.Lpivot_skip:
    inc %r10
    jmp .Lpivot_loop
    
.Lpivot_done:
    # Store pivot row in ipiv[k] (always)
    movq %r8, (%r14, %r15, 8)
    
    # Check if max element is zero
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    je .Lzero_found
    
    # Swap rows k and p if p != k
    cmp %r15, %r8
    je .Lswap_done
    
    mov %r15, %r9       # r9 = j (column to swap)
    
.Lswap_loop:
    cmp %r9, %r12
    jge .Lswap_done
    
    # Calculate addresses
    mov %r15, %rax
    imul %r12, %rax
    add %r9, %rax
    lea (%r13, %rax, 8), %r10
    
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    lea (%r13, %rax, 8), %r11
    
    # Swap A[k, j] and A[p, j]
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
    
    # Load A[i,k] and divide by A[k,k]
    mov %r10, %rax
    imul %r12, %rax
    add %r15, %rax
    lea (%r13, %rax, 8), %r9
    
    movsd (%r9), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r9)
    movsd %xmm0, %xmm4    # xmm4 = L[i,k]
    
    # Update A[i,j] -= A[i,k] * A[k,j] for j = k+1 to n-1
    mov %r15, %r11
    inc %r11
    
.Lelim_j_loop:
    cmp %r11, %r12
    jge .Lelim_i_next
    
    # Load A[k, j]
    mov %r15, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Multiply by L[i,k]
    mulsd %xmm4, %xmm0
    
    # Load A[i, j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13, %rax, 8), %rcx
    
    movsd (%rcx), %xmm3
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
    # First zero column found at k = r15
    test %rbx, %rbx
    jnz .Lk_next        # If we already found a zero column, continue
    mov %r15, %rbx      # Store the first zero column
    jmp .Lk_next
    
.Lreturn_result:
    # Return k+1 for the first zero column, or 0 if none
    test %rbx, %rbx
    jz .Lreturn_zero
    lea 1(%rbx), %rax
    jmp .Lreturn
.Lreturn_zero:
    xor %rax, %rax
    
.Lreturn:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
