.section .data
abs_mask: .quad 0x7fffffffffffffff

.section .text
.globl lu
lu:
    # Arguments: rdi = n, rsi = A, rdx = ipiv
    push %rbp
    mov %rsp, %rbp
    push %r12
    
    xor %r8, %r8         # info = 0
    xor %r9, %r9         # k = 0
    
.loop_k:
    cmp %rdi, %r9        # if k >= n, done
    jge .return_info
    
    # Find pivot: p = k, then find max |A[i*n+k]| for i >= k
    mov %r9, %r10        # p = k
    lea 1(%r9), %r11     # i = k + 1
    
.find_pivot_loop:
    cmp %rdi, %r11
    jge .pivot_found
    
    # Get A[i*n+k]
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi,%rax,8), %xmm0
    
    # Get A[p*n+k]
    mov %r10, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    # Compare absolute values: clear sign bits
    movsd abs_mask(%rip), %xmm2
    andpd %xmm2, %xmm0
    andpd %xmm2, %xmm1
    
    comisd %xmm1, %xmm0
    jbe .keep_pivot      # if |A[i*n+k]| <= |A[p*n+k]|, keep p
    mov %r11, %r10       # p = i
    
.keep_pivot:
    inc %r11
    jmp .find_pivot_loop
    
.pivot_found:
    # ipiv[k] = p
    mov %r10, (%rdx,%r9,8)
    
    # Get A[p*n+k] to check if it's zero
    mov %r10, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi,%rax,8), %xmm0
    
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .pivot_is_zero
    
    # Pivot is non-zero: swap rows if p != k
    cmp %r9, %r10
    je .skip_swap
    
    xor %r12, %r12
.swap_loop:
    cmp %rdi, %r12
    jge .skip_swap
    
    # Swap A[k*n+j] and A[p*n+j]
    mov %r9, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm0
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    mov %r9, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm1, (%rsi,%rax,8)
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm0, (%rsi,%rax,8)
    
    inc %r12
    jmp .swap_loop
    
.skip_swap:
    # Scale: A[i*n+k] /= A[k*n+k]
    mov %r9, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi,%rax,8), %xmm2
    
    lea 1(%r9), %r11
.scale_loop:
    cmp %rdi, %r11
    jge .scale_done
    
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi,%rax,8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    inc %r11
    jmp .scale_loop
    
.scale_done:
    jmp .elimination
    
.pivot_is_zero:
    test %r8, %r8
    jnz .elimination
    mov %r9, %r8
    inc %r8
    
.elimination:
    # A[i*n+j] -= A[i*n+k] * A[k*n+j] for i,j > k
    lea 1(%r9), %r11
.elim_i:
    cmp %rdi, %r11
    jge .elim_done
    
    lea 1(%r9), %r12
.elim_j:
    cmp %rdi, %r12
    jge .elim_j_done
    
    # Get A[i*n+k]
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi,%rax,8), %xmm0
    
    # Get A[k*n+j]
    mov %r9, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    # Get A[i*n+j]
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm2
    
    mulsd %xmm1, %xmm0
    subsd %xmm0, %xmm2
    
    # Store A[i*n+j]
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm2, (%rsi,%rax,8)
    
    inc %r12
    jmp .elim_j
    
.elim_j_done:
    inc %r11
    jmp .elim_i
    
.elim_done:
    inc %r9
    jmp .loop_k
    
.return_info:
    mov %r8, %rax
    pop %r12
    pop %rbp
    ret
