.globl lu
lu:
    # rdi = n, rsi = A, rdx = ipiv
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = A
    mov %rdx, %r14          # r14 = ipiv
    xor %r15, %r15          # r15 = k = 0
    
.Lk_loop:
    cmp %r15, %r12
    jge .Lreturn_zero
    
    # Find pivot: ipiv_k = k initially
    mov %r15, %rbx          # rbx = ipiv_k
    
    # Load A[k*n + k] and get absolute value
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # Absolute value: use AND to clear sign bit
    movsd %xmm0, %xmm7      # Copy for comparison
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm7
    jae .Lno_negate_init
    # Negate: subtract from 0
    xorpd %xmm0, %xmm0
    subsd %xmm7, %xmm0
    jmp .Linit_abs_done
.Lno_negate_init:
    movsd %xmm7, %xmm0
.Linit_abs_done:
    
    # Search for larger pivot from row k+1 to n-1
    mov %r15, %r8
    inc %r8                 # i = k+1
    
.Lsearch_pivot:
    cmp %r8, %r12
    jge .Lpivot_found
    
    # Get A[i*n + k]
    mov %r8, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13,%rax,8), %xmm1
    
    # Absolute value
    movsd %xmm1, %xmm7
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm7
    jae .Lno_negate_cand
    xorpd %xmm1, %xmm1
    subsd %xmm7, %xmm1
    jmp .Lcand_abs_done
.Lno_negate_cand:
    movsd %xmm7, %xmm1
.Lcand_abs_done:
    
    # Compare with max
    comisd %xmm0, %xmm1
    jbe .Lno_pivot_update
    
    movsd %xmm1, %xmm0
    mov %r8, %rbx
    
.Lno_pivot_update:
    inc %r8
    jmp .Lsearch_pivot
    
.Lpivot_found:
    # Store ipiv[k]
    mov %rbx, (%r14,%r15,8)
    
    # Check if pivot is zero
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lsingular
    
    # Swap rows k and ipiv_k if needed
    cmp %r15, %rbx
    je .Lno_swap
    
    xor %r8, %r8            # j = 0
.Lswap_loop:
    cmp %r8, %r12
    jge .Lswap_done
    
    # Swap A[k*n+j] with A[ipiv_k*n+j]
    mov %r15, %rax
    imul %r12, %rax
    add %r8, %rax           # rax = k*n + j
    
    mov %rbx, %rcx
    imul %r12, %rcx
    add %r8, %rcx           # rcx = ipiv_k*n + j
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rcx,8)
    
    inc %r8
    jmp .Lswap_loop
    
.Lswap_done:
.Lno_swap:
    
    # Load pivot A[k*n + k]
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # Scale column k: A[i*n + k] /= pivot for i = k+1 to n-1
    mov %r15, %r8
    inc %r8
    
.Lscale_loop:
    cmp %r8, %r12
    jge .Lscale_done
    
    mov %r8, %rax
    imul %r12, %rax
    add %r15, %rax
    
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    inc %r8
    jmp .Lscale_loop
    
.Lscale_done:
    
    # Elimination: A[i*n + j] -= A[i*n + k] * A[k*n + j]
    mov %r15, %r8
    inc %r8                 # i = k+1
    
.Lelim_i:
    cmp %r8, %r12
    jge .Lelim_done
    
    # Load A[i*n + k]
    mov %r8, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13,%rax,8), %xmm2
    
    # j = k+1
    mov %r15, %r9
    inc %r9
    
.Lelim_j:
    cmp %r9, %r12
    jge .Lelim_j_done
    
    # A[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm3
    
    # A[k*n + j]
    mov %r15, %rcx
    imul %r12, %rcx
    add %r9, %rcx
    movsd (%r13,%rcx,8), %xmm4
    
    # A[i*n + j] -= A[i*n + k] * A[k*n + j]
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd %xmm3, (%r13,%rax,8)
    
    inc %r9
    jmp .Lelim_j
    
.Lelim_j_done:
    inc %r8
    jmp .Lelim_i
    
.Lelim_done:
    inc %r15
    jmp .Lk_loop
    
.Lsingular:
    mov %r15, %rax
    inc %rax
    jmp .Ldone
    
.Lreturn_zero:
    xor %rax, %rax
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
