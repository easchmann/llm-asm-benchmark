.globl lu
.text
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
    
    # Save arguments
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13      # r13 = A
    mov %rdx, %r14      # r14 = ipiv
    
    xor %r15d, %r15d    # r15 = info (initialize to 0)
    xor %rbx, %rbx      # rbx = k (outer loop counter)
    
    # Check if n < 1
    cmp $1, %r12
    jl .Lreturn
    
.Louter_k:
    cmp %rbx, %r12
    jle .Lreturn
    
    # Find pivot: p = k
    mov %rbx, %r8       # r8 = p
    mov %rbx, %r9       # r9 = i (inner loop)
    add $1, %r9
    
    # Find max absolute value in column k from row k+1 to n-1
.Lfind_pivot:
    cmp %r9, %r12
    jle .Lpivot_found
    
    # Calculate indices: A[i*n + k] and A[p*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax      # rax = i*n + k
    
    mov %r8, %rcx
    imul %r12, %rcx
    add %rbx, %rcx      # rcx = p*n + k
    
    # Load A[i*n + k] and A[p*n + k] as doubles
    movsd (%r13,%rax,8), %xmm0    # xmm0 = A[i*n + k]
    movsd (%r13,%rcx,8), %xmm1    # xmm1 = A[p*n + k]
    
    # Take absolute values
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm2
    psrlq $1, %xmm2             # xmm2 = mask for absolute value
    andpd %xmm2, %xmm0
    andpd %xmm2, %xmm1
    
    # Compare fabs(A[i*n + k]) > fabs(A[p*n + k])
    comisd %xmm1, %xmm0
    jbe .Lpivot_not_better
    mov %r9, %r8                # p = i
    
.Lpivot_not_better:
    add $1, %r9
    jmp .Lfind_pivot
    
.Lpivot_found:
    # ipiv[k] = p
    mov %r8, (%r14,%rbx,8)
    
    # Calculate A[p*n + k]
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax              # rax = p*n + k
    movsd (%r13,%rax,8), %xmm0  # xmm0 = A[p*n + k]
    
    # Check if A[p*n + k] != 0.0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lzero_pivot
    
    # Non-zero pivot: swap rows if p != k
    cmp %r8, %rbx
    je .Lno_swap
    
    # Swap rows k and p
    xor %r9, %r9        # r9 = j
.Lswap_loop:
    cmp %r9, %r12
    jle .Lno_swap
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax       # rax = k*n + j
    
    mov %r8, %rcx
    imul %r12, %rcx
    add %r9, %rcx       # rcx = p*n + j
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rcx,8)
    
    add $1, %r9
    jmp .Lswap_loop
    
.Lno_swap:
    # Divide A[i*n + k] by A[k*n + k] for i = k+1 to n-1
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax      # rax = k*n + k
    movsd (%r13,%rax,8), %xmm0  # xmm0 = A[k*n + k]
    
    mov %rbx, %r9
    add $1, %r9         # r9 = i = k+1
    
.Ldiv_loop:
    cmp %r9, %r12
    jle .Ldiv_done
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax      # rax = i*n + k
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    add $1, %r9
    jmp .Ldiv_loop
    
.Ldiv_done:
    jmp .Lelim_loop
    
.Lzero_pivot:
    # Zero pivot: set info = k+1 if info was 0
    cmp $0, %r15d
    jne .Lelim_loop
    mov %rbx, %r15
    add $1, %r15        # info = k + 1
    
.Lelim_loop:
    # Elimination: A[i*n + j] -= A[i*n + k] * A[k*n + j] for i,j > k
    mov %rbx, %r9
    add $1, %r9         # r9 = i = k+1
    
.Lelim_i_loop:
    cmp %r9, %r12
    jle .Lelim_done
    
    mov %rbx, %r10
    add $1, %r10        # r10 = j = k+1
    
.Lelim_j_loop:
    cmp %r10, %r12
    jle .Lelim_i_next
    
    # Load A[i*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax      # rax = i*n + k
    movsd (%r13,%rax,8), %xmm0
    
    # Load A[k*n + j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax      # rax = k*n + j
    movsd (%r13,%rax,8), %xmm1
    
    # Compute A[i*n + k] * A[k*n + j]
    mulsd %xmm1, %xmm0
    
    # Load A[i*n + j]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax      # rax = i*n + j
    movsd (%r13,%rax,8), %xmm1
    
    # A[i*n + j] -= A[i*n + k] * A[k*n + j]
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
