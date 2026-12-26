.globl lu
lu:
    push %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    
    cmpq $0, %rdi
    jle .Ldone_all
    
    movq $-1, -8(%rbp)    # Store -1 as marker for "no zero column found yet"
    
    xorq %r8, %r8         # k = 0 (current column)
    
.Lcolumn_loop:
    cmpq %r8, %rdi
    jle .Ldone_columns
    
    # Find pivot in column k, rows k to n-1
    movq %r8, %r10        # pivot_row = k
    movq %r8, %r9
    imulq %rdi, %r9
    addq %r8, %r9
    movsd (%rsi, %r9, 8), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lfirst_positive
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.Lfirst_positive:
    # xmm0 now has |A[k,k]|
    
    movq %r8, %r9
    addq $1, %r9
    
.Lfind_pivot:
    cmpq %rdi, %r9
    jge .Lpivot_found
    
    movq %r9, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    
    movsd (%rsi, %r11, 8), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jae .Lcurrent_positive
    subsd %xmm2, %xmm3
    movsd %xmm3, %xmm2
.Lcurrent_positive:
    
    comisd %xmm0, %xmm2
    jbe .Lnot_larger
    movsd %xmm2, %xmm0
    movq %r9, %r10
.Lnot_larger:
    addq $1, %r9
    jmp .Lfind_pivot
    
.Lpivot_found:
    # Always store the pivot row index
    movq %r10, (%rdx, %r8, 8)
    
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lzero_pivot
    
    # Swap rows k and pivot_row if different
    cmpq %r8, %r10
    je .Lno_swap
    
    xorq %r9, %r9
.Lswap_loop:
    cmpq %rdi, %r9
    jge .Lswap_done
    
    movq %r8, %r11
    imulq %rdi, %r11
    addq %r9, %r11
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    
    movsd (%rsi, %r11, 8), %xmm0
    movsd (%rsi, %rax, 8), %xmm1
    movsd %xmm0, (%rsi, %rax, 8)
    movsd %xmm1, (%rsi, %r11, 8)
    
    addq $1, %r9
    jmp .Lswap_loop
    
.Lswap_done:
.Lno_swap:
    
    # Get diagonal element for division
    movq %r8, %r9
    imulq %rdi, %r9
    addq %r8, %r9
    movsd (%rsi, %r9, 8), %xmm5
    
    # Divide elements below diagonal
    movq %r8, %r9
    addq $1, %r9
    
.Ldivide_loop:
    cmpq %rdi, %r9
    jge .Ldivide_done
    
    movq %r9, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    
    movsd (%rsi, %r11, 8), %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (%rsi, %r11, 8)
    
    addq $1, %r9
    jmp .Ldivide_loop
    
.Ldivide_done:
    
    # Update rows below
    movq %r8, %r9
    addq $1, %r9
    
.Lupdate_rows:
    cmpq %rdi, %r9
    jge .Lupdate_done
    
    movq %r9, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    movsd (%rsi, %r11, 8), %xmm6
    
    movq %r8, %rcx
    addq $1, %rcx
    
.Lupdate_cols:
    cmpq %rdi, %rcx
    jge .Lupdate_cols_done
    
    movq %r8, %r11
    imulq %rdi, %r11
    addq %rcx, %r11
    
    movq %r9, %rax
    imulq %rdi, %rax
    addq %rcx, %rax
    
    movsd (%rsi, %r11, 8), %xmm0
    movsd (%rsi, %rax, 8), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm6, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, (%rsi, %rax, 8)
    
    addq $1, %rcx
    jmp .Lupdate_cols
    
.Lupdate_cols_done:
    addq $1, %r9
    jmp .Lupdate_rows
    
.Lupdate_done:
    jmp .Lnext_column
    
.Lzero_pivot:
    # Check if first zero pivot
    movq -8(%rbp), %rax
    cmpq $-1, %rax
    jne .Lnext_column
    movq %r8, -8(%rbp)
    
.Lnext_column:
    addq $1, %r8
    jmp .Lcolumn_loop
    
.Ldone_columns:
    movq -8(%rbp), %rax
    cmpq $-1, %rax
    je .Lreturn_zero
    addq $1, %rax
    jmp .Ldone
    
.Lreturn_zero:
    xorq %rax, %rax
    
.Ldone:
    addq $16, %rsp
    pop %rbp
    ret
    
.Ldone_all:
    xorq %rax, %rax
    ret
