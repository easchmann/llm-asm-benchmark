.globl lu
.type lu, @function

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
    sub $8, %rsp
    
    # r12 = n
    # r13 = A
    # r14 = ipiv
    # r15 = info (return value)
    # rbx = k (outer loop counter)
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    xor %r15, %r15      # info = 0
    xor %rbx, %rbx      # k = 0
    
.outer_loop:
    cmp %rbx, %r12
    jle .outer_done
    
    # Find pivot: p = k
    mov %rbx, %r8       # p = k
    mov %rbx, %r9       # i = k + 1
    inc %r9
    
    # max_abs = fabs(A[k * n + k])
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax      # index: k*n + k
    movsd (%r13,%rax,8), %xmm0
    andpd .abs_mask(%rip), %xmm0  # fabs
    movsd %xmm0, %xmm1 # max_abs in xmm1
    
.pivot_loop:
    cmp %r9, %r12
    jle .pivot_done
    
    # i_idx = i * n + k
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    andpd .abs_mask(%rip), %xmm0  # fabs(A[i*n+k])
    
    # compare with max_abs
    ucomisd %xmm1, %xmm0
    jbe .pivot_no_update
    
    # p = i, update max_abs
    mov %r9, %r8
    movsd %xmm0, %xmm1
    
.pivot_no_update:
    inc %r9
    jmp .pivot_loop
    
.pivot_done:
    # ipiv[k] = p
    mov %r8, (%r14,%rbx,8)
    
    # Check if A[p*n+k] != 0.0
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # Compare with 0.0
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    je .pivot_zero
    
    # A[p*n+k] != 0, swap rows if p != k
    cmp %rbx, %r8
    je .no_swap
    
    # Swap rows k and p
    xor %r9, %r9        # j = 0
.swap_loop:
    cmp %r9, %r12
    jle .swap_done
    
    # Swap A[k*n+j] and A[p*n+j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax       # k*n+j
    
    mov %r8, %rcx
    imul %r12, %rcx
    add %r9, %rcx       # p*n+j
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rcx,8)
    
    inc %r9
    jmp .swap_loop
    
.swap_done:
.no_swap:
    # Divide A[i*n+k] by A[k*n+k] for i > k
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0  # A[k*n+k]
    
    mov %rbx, %r9
    inc %r9             # i = k + 1
    
.divide_loop:
    cmp %r9, %r12
    jle .divide_done
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax      # i*n+k
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    inc %r9
    jmp .divide_loop
    
.divide_done:
    jmp .elimination
    
.pivot_zero:
    # A[p*n+k] == 0, set info if not already set
    cmp $0, %r15
    jne .elimination
    mov %rbx, %r15
    inc %r15            # info = k + 1
    
.elimination:
    # Update submatrix: A[i*n+j] -= A[i*n+k] * A[k*n+j]
    # for i > k, j > k
    
    mov %rbx, %r9
    inc %r9             # i = k + 1
    
.elim_i_loop:
    cmp %r9, %r12
    jle .outer_loop_next
    
    mov %rbx, %r10
    inc %r10            # j = k + 1
    
.elim_j_loop:
    cmp %r10, %r12
    jle .elim_i_next
    
    # A[i*n+k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # A[k*n+j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm1
    
    # A[i*n+k] * A[k*n+j]
    mulsd %xmm1, %xmm0
    
    # A[i*n+j] -= product
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    inc %r10
    jmp .elim_j_loop
    
.elim_i_next:
    inc %r9
    jmp .elim_i_loop
    
.outer_loop_next:
    inc %rbx
    jmp .outer_loop
    
.outer_done:
    mov %r15, %rax      # return info
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
