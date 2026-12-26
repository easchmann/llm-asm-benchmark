.section .text
.globl lu

lu:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = A
    movq %rdx, %r14        # r14 = ipiv
    xorq %r15, %r15        # r15 = info = 0
    xorq %rbx, %rbx        # rbx = k = 0
    
.loop_k:
    cmpq %rbx, %r12
    jle .loop_k_end
    
    # Find pivot: p = argmax(|A[i][k]|) for i >= k
    movq %rbx, %r8         # r8 = p = k initially
    
    # Get |A[k][k]|
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    mulsd %xmm0, %xmm0     # xmm0 = A[k][k]^2
    sqrtsd %xmm0, %xmm2    # xmm2 = |A[k][k]|
    
    movq %rbx, %r9
    incq %r9               # r9 = i = k+1
    
.find_pivot:
    cmpq %r9, %r12
    jle .pivot_found
    
    movq %r9, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    mulsd %xmm0, %xmm0     # xmm0 = A[i][k]^2
    sqrtsd %xmm0, %xmm0    # xmm0 = |A[i][k]|
    
    ucomisd %xmm2, %xmm0
    jbe .pivot_next
    
    movsd %xmm0, %xmm2
    movq %r9, %r8
    
.pivot_next:
    incq %r9
    jmp .find_pivot
    
.pivot_found:
    # ipiv[k] = p
    movq %r8, (%r14,%rbx,8)
    
    # Get A[p][k]
    movq %r8, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .zero_piv
    
    # Swap rows k and p if needed
    cmpq %r8, %rbx
    je .after_swap
    
    xorq %r9, %r9          # j = 0
.swap_loop:
    cmpq %r9, %r12
    jle .after_swap
    
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movq %r8, %rcx
    imulq %r12, %rcx
    addq %r9, %rcx
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rcx,8)
    
    incq %r9
    jmp .swap_loop
    
.after_swap:
    # Scale column k: A[i][k] /= A[k][k]
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm2
    
    movq %rbx, %r9
    incq %r9
    
.scale_loop:
    cmpq %r9, %r12
    jle .scale_end
    
    movq %r9, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    
    incq %r9
    jmp .scale_loop
    
.scale_end:
    jmp .eliminate
    
.zero_piv:
    cmpq $0, %r15
    jne .eliminate
    movq %rbx, %r15
    incq %r15
    
.eliminate:
    # A[i][j] -= A[i][k] * A[k][j] for i > k, j > k
    movq %rbx, %r9
    incq %r9
    
.elim_i:
    cmpq %r9, %r12
    jle .next_k
    
    movq %r9, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm3
    
    movq %rbx, %r10
    incq %r10
    
.elim_j:
    cmpq %r10, %r12
    jle .next_i
    
    movq %r9, %rax
    imulq %r12, %rax
    addq %r10, %rax
    movsd (%r13,%rax,8), %xmm0
    
    movq %rbx, %rcx
    imulq %r12, %rcx
    addq %r10, %rcx
    movsd (%r13,%rcx,8), %xmm1
    
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    
    movq %r9, %rax
    imulq %r12, %rax
    addq %r10, %rax
    movsd %xmm0, (%r13,%rax,8)
    
    incq %r10
    jmp .elim_j
    
.next_i:
    incq %r9
    jmp .elim_i
    
.next_k:
    incq %rbx
    jmp .loop_k
    
.loop_k_end:
    movq %r15, %rax
    
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
