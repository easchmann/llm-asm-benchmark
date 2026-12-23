.globl lu
.text
lu:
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
    
    xor %r15d, %r15d    # r15 = info
    xor %rbx, %rbx      # rbx = k
    
    cmp $1, %r12
    jl .Lreturn
    
.Louter_k:
    cmp %rbx, %r12
    jle .Lreturn
    
    mov %rbx, %r8       # r8 = p = k
    mov %rbx, %r9       # r9 = i = k+1
    add $1, %r9
    
.Lfind_pivot:
    cmp %r9, %r12
    jle .Lpivot_found
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax      # rax = i*n + k
    movsd (%r13,%rax,8), %xmm0
    
    mov %r8, %rcx
    imul %r12, %rcx
    add %rbx, %rcx      # rcx = p*n + k
    movsd (%r13,%rcx,8), %xmm1
    
    # Take absolute values
    movsd .Lsign_mask(%rip), %xmm2
    andpd %xmm2, %xmm0
    andpd %xmm2, %xmm1
    
    comisd %xmm1, %xmm0
    jbe .Lpivot_not_better
    mov %r9, %r8
    
.Lpivot_not_better:
    add $1, %r9
    jmp .Lfind_pivot
    
.Lpivot_found:
    mov %r8, (%r14,%rbx,8)  # ipiv[k] = p
    
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lzero_pivot
    
    cmp %r8, %rbx
    je .Lno_swap
    
    xor %r9, %r9
.Lswap_loop:
    cmp %r9, %r12
    jle .Lno_swap
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    mov %r8, %rcx
    imul %r12, %rcx
    add %r9, %rcx
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rcx,8)
    
    add $1, %r9
    jmp .Lswap_loop
    
.Lno_swap:
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    mov %rbx, %r9
    add $1, %r9
    
.Ldiv_loop:
    cmp %r9, %r12
    jle .Ldiv_done
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    add $1, %r9
    jmp .Ldiv_loop
    
.Ldiv_done:
    jmp .Lelim_loop
    
.Lzero_pivot:
    cmp $0, %r15d
    jne .Lelim_loop
    mov %rbx, %r15
    add $1, %r15
    
.Lelim_loop:
    mov %rbx, %r9
    add $1, %r9
    
.Lelim_i_loop:
    cmp %r9, %r12
    jle .Lelim_done
    
    mov %rbx, %r10
    add $1, %r10
    
.Lelim_j_loop:
    cmp %r10, %r12
    jle .Lelim_i_next
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm1
    
    mulsd %xmm1, %xmm0
    
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm1
    
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    add $1, %r10
    jmp .Lelim_j_loop
    
.Lelim_i_next:
    add $1, %r9
    jmp .Lelim_i_loop
    
.Lelim_done:
    add $1, %rbx
    jmp .Louter_k
    
.Lreturn:
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.align 8
.Lsign_mask: .quad 0x7fffffffffffffff
