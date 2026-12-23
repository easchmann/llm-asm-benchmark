.globl lu

lu:
    # rdi = n
    # rsi = A
    # rdx = ipiv
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate space for local variables
    sub $48, %rsp
    
    # Local variables (offset from rbp):
    # -8: k
    # -16: p
    # -24: i
    # -32: j
    # -40: info
    # -48: scratch
    
    xor %r8, %r8           # info = 0
    mov %r8, -40(%rbp)
    
    xor %r9, %r9           # k = 0
    mov %r9, -8(%rbp)
    
.k_loop:
    cmp %r9, %rdi
    jle .k_loop_end
    
    # p = k
    mov %r9, %r10
    mov %r10, -16(%rbp)
    
    # Find pivot: for (long i = k + 1; i < n; i++)
    mov %r9, %r11
    add $1, %r11           # i = k + 1
    
.pivot_loop:
    cmp %r11, %rdi
    jle .pivot_loop_end
    
    # if (fabs(A[i * n + k]) > fabs(A[p * n + k]))
    # Calculate A[i * n + k]
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax          # index = i * n + k
    movsd (%rsi, %rax, 8), %xmm0  # xmm0 = A[i * n + k]
    
    # Calculate A[p * n + k]
    mov %r10, %rax
    imul %rdi, %rax
    add %r9, %rax          # index = p * n + k
    movsd (%rsi, %rax, 8), %xmm1  # xmm1 = A[p * n + k]
    
    # fabs
    movsd .abs_mask(%rip), %xmm2
    andpd %xmm2, %xmm0
    andpd %xmm2, %xmm1
    
    # Compare
    comisd %xmm1, %xmm0
    jbe .pivot_no_update
    mov %r11, %r10
    mov %r11, -16(%rbp)
    
.pivot_no_update:
    add $1, %r11
    jmp .pivot_loop
    
.pivot_loop_end:
    # ipiv[k] = p
    mov %r10, (%rdx, %r9, 8)
    
    # Check if A[p * n + k] != 0.0
    mov %r10, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .zero_pivot
    
    # if (p != k) swap rows
    cmp %r9, %r10
    je .no_swap
    
    xor %r12, %r12         # j = 0
.swap_loop:
    cmp %r12, %rdi
    jge .swap_loop_end
    
    # Swap A[k * n + j] and A[p * n + j]
    mov %r9, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm1
    
    mov %r9, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm1, (%rsi, %rax, 8)
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm0, (%rsi, %rax, 8)
    
    add $1, %r12
    jmp .swap_loop
    
.swap_loop_end:
.no_swap:
    
    # Divide: for (long i = k + 1; i < n; i++) A[i * n + k] /= A[k * n + k]
    mov %r9, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm2  # xmm2 = A[k * n + k]
    
    mov %r9, %r11
    add $1, %r11           # i = k + 1
    
.divide_loop:
    cmp %r11, %rdi
    jge .divide_loop_end
    
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%rsi, %rax, 8)
    
    add $1, %r11
    jmp .divide_loop
    
.divide_loop_end:
    jmp .elimination
    
.zero_pivot:
    # else if (!info) info = k + 1
    mov -40(%rbp), %r8
    cmp $0, %r8
    jne .elimination
    mov %r9, %r8
    add $1, %r8
    mov %r8, -40(%rbp)
    
.elimination:
    # Update: for (long i = k + 1; i < n; i++)
    #           for (long j = k + 1; j < n; j++)
    #             A[i * n + j] -= A[i * n + k] * A[k * n + j];
    
    mov %r9, %r11
    add $1, %r11           # i = k + 1
    
.elim_i_loop:
    cmp %r11, %rdi
    jge .elim_i_loop_end
    
    mov %r9, %r12
    add $1, %r12           # j = k + 1
    
.elim_j_loop:
    cmp %r12, %rdi
    jge .elim_j_loop_end
    
    # A[i * n + j] -= A[i * n + k] * A[k * n + j]
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm0  # xmm0 = A[i * n + k]
    
    mov %r9, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm1  # xmm1 = A[k * n + j]
    
    mulsd %xmm1, %xmm0
    
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm1  # xmm1 = A[i * n + j]
    
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rax, 8)
    
    add $1, %r12
    jmp .elim_j_loop
    
.elim_j_loop_end:
    add $1, %r11
    jmp .elim_i_loop
    
.elim_i_loop_end:
    
    add $1, %r9
    mov %r9, -8(%rbp)
    jmp .k_loop
    
.k_loop_end:
    mov -40(%rbp), %rax    # return info
    
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.abs_mask:
    .quad 0x7fffffffffffffff
