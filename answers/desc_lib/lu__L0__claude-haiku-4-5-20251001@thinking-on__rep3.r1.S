.globl lu

lu:
    xorq %r8, %r8              # info = 0
    xorq %r9, %r9              # k = 0
    cmpq $0, %rdi
    jle .Ldone
    
    # Load absolute value mask: 0x7fffffffffffffff into xmm8
    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm8
    pshufd $0x44, %xmm8, %xmm8  # Duplicate to fill 128 bits
    
.Louter_k_loop:
    cmpq %rdi, %r9
    jge .Ldone
    
    movq %r9, %r10             # p = k
    movq %r9, %r11
    incq %r11                  # i = k + 1
    
.Lpivot_search:
    cmpq %rdi, %r11
    jge .Lpivot_found
    
    # Compare |A[p*n+k]| with |A[i*n+k]|
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm0  # A[p*n+k]
    
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm1  # A[i*n+k]
    
    # Get absolute values by clearing sign bits
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    andpd %xmm8, %xmm2
    andpd %xmm8, %xmm3
    
    ucomisd %xmm2, %xmm3
    jbe .Lno_pivot_update
    movq %r11, %r10            # p = i
    
.Lno_pivot_update:
    incq %r11
    jmp .Lpivot_search
    
.Lpivot_found:
    movq %r10, (%rdx,%r9,8)    # ipiv[k] = p
    
    # Get pivot element A[p*n+k]
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm0
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lpivot_zero
    
    # Swap rows k and p if necessary
    cmpq %r9, %r10
    je .Lskip_row_swap
    
    xorq %rax, %rax            # j = 0
.Lswap_loop:
    cmpq %rdi, %rax
    jge .Lswap_done
    
    movq %r9, %r11
    imulq %rdi, %r11
    addq %rax, %r11            # r11 = k*n+j
    
    movq %r10, %rcx
    imulq %rdi, %rcx
    addq %rax, %rcx            # rcx = p*n+j
    
    movsd (%rsi,%r11,8), %xmm0
    movsd (%rsi,%rcx,8), %xmm1
    movsd %xmm0, (%rsi,%rcx,8)
    movsd %xmm1, (%rsi,%r11,8)
    
    incq %rax
    jmp .Lswap_loop
    
.Lswap_done:
.Lskip_row_swap:
    
    # Divide A[i*n+k] by A[k*n+k]
    movq %r9, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm1  # A[k*n+k]
    
    movq %r9, %r11
    incq %r11
.Ldiv_loop:
    cmpq %rdi, %r11
    jge .Ldiv_done
    
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    
    movsd (%rsi,%rax,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    incq %r11
    jmp .Ldiv_loop
    
.Ldiv_done:
    jmp .Lupdate_submatrix
    
.Lpivot_zero:
    cmpq $0, %r8
    jne .Lupdate_submatrix
    movq %r9, %r8
    incq %r8
    
.Lupdate_submatrix:
    
    # A[i*n+j] -= A[i*n+k] * A[k*n+j]
    movq %r9, %r11
    incq %r11
.Lsubmat_i_loop:
    cmpq %rdi, %r11
    jge .Lsubmat_i_done
    
    movq %r9, %rcx
    incq %rcx
.Lsubmat_j_loop:
    cmpq %rdi, %rcx
    jge .Lsubmat_j_next_i
    
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm0  # A[i*n+k]
    
    movq %r9, %rax
    imulq %rdi, %rax
    addq %rcx, %rax
    movsd (%rsi,%rax,8), %xmm1  # A[k*n+j]
    
    mulsd %xmm1, %xmm0
    
    movq %r11, %rax
    imulq %rdi, %rax
    addq %rcx, %rax
    movsd (%rsi,%rax,8), %xmm1  # A[i*n+j]
    
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    
    incq %rcx
    jmp .Lsubmat_j_loop
    
.Lsubmat_j_next_i:
    incq %r11
    jmp .Lsubmat_i_loop
    
.Lsubmat_i_done:
    
    incq %r9
    jmp .Louter_k_loop
    
.Ldone:
    movq %r8, %rax
    ret
