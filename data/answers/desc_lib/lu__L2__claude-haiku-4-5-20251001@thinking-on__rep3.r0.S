.globl lu
lu:
    # Arguments:
    # rdi = n
    # rsi = A (double*)
    # rdx = ipiv (long*)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = A
    mov %rdx, %r14      # r14 = ipiv
    xor %r15, %r15      # r15 = k = 0
    
    cmp $1, %r12
    jl .Lreturn_zero
    
.Lk_loop:
    cmp %r15, %r12
    jge .Lreturn_zero
    
    # Find pivot in column k starting from row k
    # ipiv_k = k initially, max_abs = |A[k*n + k]|
    mov %r15, %rbx      # rbx = ipiv_k
    
    # Calculate offset k*n + k
    mov %r15, %rax
    imul %r12, %rax     # rax = k*n
    add %r15, %rax      # rax = k*n + k
    
    movsd (%r13,%rax,8), %xmm0  # xmm0 = A[k*n + k]
    
    # Get absolute value of xmm0
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jae .Labs_first_done
    # xmm0 was negative, negate it
    movsd .Lconst_neg_one(%rip), %xmm2
    mulsd %xmm2, %xmm0
.Labs_first_done:
    
    # Search for larger pivot from row k+1 to n-1
    mov %r15, %r8
    inc %r8             # i = k+1
    
.Lsearch_pivot:
    cmp %r8, %r12
    jge .Lpivot_found
    
    # Get A[i*n + k]
    mov %r8, %rax
    imul %r12, %rax     # rax = i*n
    add %r15, %rax      # rax = i*n + k
    
    movsd (%r13,%rax,8), %xmm1  # xmm1 = A[i*n + k]
    
    # Get absolute value
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jae .Labs_candidate_done
    movsd .Lconst_neg_one(%rip), %xmm3
    mulsd %xmm3, %xmm1
.Labs_candidate_done:
    
    # Compare |A[i*n + k]| with current maximum in xmm0
    comisd %xmm0, %xmm1
    jbe .Lno_pivot_update
    
    movsd %xmm1, %xmm0  # Update maximum
    mov %r8, %rbx       # Update ipiv_k
    
.Lno_pivot_update:
    inc %r8
    jmp .Lsearch_pivot
    
.Lpivot_found:
    # Store ipiv[k] = ipiv_k
    mov %rbx, (%r14,%r15,8)
    
    # Check if pivot is zero
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lsingular
    
    # Swap rows k and ipiv_k if they differ
    cmp %r15, %rbx
    je .Lno_swap
    
    # Swap all elements in rows k and ipiv_k
    xor %r8, %r8        # j = 0
    mov %r15, %rax
    imul %r12, %rax     # rax = k*n
    mov %rbx, %rcx
    imul %r12, %rcx     # rcx = ipiv_k*n
    
.Lswap_loop:
    cmp %r8, %r12
    jge .Lswap_done
    
    # Swap A[k*n + j] with A[ipiv_k*n + j]
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rcx,8)
    
    add $1, %rax
    add $1, %rcx
    inc %r8
    jmp .Lswap_loop
    
.Lswap_done:
.Lno_swap:
    
    # Load pivot value A[k*n + k]
    mov %r15, %rax
    imul %r12, %rax     # rax = k*n
    add %r15, %rax      # rax = k*n + k
    movsd (%r13,%rax,8), %xmm0
    
    # Scale column k: A[i*n + k] /= A[k*n + k] for i = k+1 to n-1
    mov %r15, %r8
    inc %r8             # i = k+1
    
.Lscale_loop:
    cmp %r8, %r12
    jge .Lscale_done
    
    mov %r8, %rax
    imul %r12, %rax     # rax = i*n
    add %r15, %rax      # rax = i*n + k
    
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    inc %r8
    jmp .Lscale_loop
    
.Lscale_done:
    
    # Elimination: A[i*n + j] -= A[i*n + k] * A[k*n + j]
    # for i = k+1 to n-1, j = k+1 to n-1
    
    mov %r15, %r8
    inc %r8             # i = k+1
    
.Lelim_i_loop:
    cmp %r8, %r12
    jge .Lelim_done
    
    # Load A[i*n + k]
    mov %r8, %rax
    imul %r12, %rax     # rax = i*n
    add %r15, %rax      # rax = i*n + k
    movsd (%r13,%rax,8), %xmm2
    
    # Inner loop over j
    mov %r15, %r9
    inc %r9             # j = k+1
    
.Lelim_j_loop:
    cmp %r9, %r12
    jge .Lelim_j_done
    
    # Load A[i*n + j]
    mov %r8, %rax
    imul %r12, %rax     # rax = i*n
    add %r9, %rax       # rax = i*n + j
    movsd (%r13,%rax,8), %xmm3
    
    # Load A[k*n + j]
    mov %r15, %rcx
    imul %r12, %rcx     # rcx = k*n
    add %r9, %rcx       # rcx = k*n + j
    movsd (%r13,%rcx,8), %xmm4
    
    # Compute A[i*n + j] -= A[i*n + k] * A[k*n + j]
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd %xmm3, (%r13,%rax,8)
    
    inc %r9
    jmp .Lelim_j_loop
    
.Lelim_j_done:
    inc %r8
    jmp .Lelim_i_loop
    
.Lelim_done:
    
    # Next elimination step
    inc %r15
    jmp .Lk_loop
    
.Lsingular:
    # Return k+1 (first singular column)
    mov %r15, %rax
    inc %rax
    jmp .Ldone
    
.Lreturn_zero:
    xor %rax, %rax      # Return 0 (success)
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.Lconst_neg_one:
    .double -1.0
