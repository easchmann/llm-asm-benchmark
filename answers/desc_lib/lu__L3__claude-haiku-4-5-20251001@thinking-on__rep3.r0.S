.globl lu
lu:
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    mov $-1, %rax
    mov %rax, -8(%rbp)
    
    cmp $0, %rdi
    jle .Lreturn_zero
    
    xor %r8, %r8
    
.Lcolumn_loop:
    cmp %r8, %rdi
    jge .Ldone_columns
    
    mov %r8, %r10
    mov %r8, %r9
    imul %rdi, %r9
    add %r8, %r9
    
    movsd (%rsi, %r9, 8), %xmm1
    movsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jae .Lmax_positive
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, %xmm0
.Lmax_positive:
    
    mov %r8, %r9
    add $1, %r9
    
.Lfind_pivot_loop:
    cmp %rdi, %r9
    jge .Lpivot_found
    
    mov %r9, %r11
    imul %rdi, %r11
    add %r8, %r11
    
    movsd (%rsi, %r11, 8), %xmm1
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jae .Lval_positive
    xorpd %xmm4, %xmm4
    subsd %xmm2, %xmm4
    movsd %xmm4, %xmm2
.Lval_positive:
    
    comisd %xmm0, %xmm2
    jbe .Lnot_greater
    movsd %xmm2, %xmm0
    mov %r9, %r10
    
.Lnot_greater:
    add $1, %r9
    jmp .Lfind_pivot_loop
    
.Lpivot_found:
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lzero_pivot
    
    mov %r10, (%rdx, %r8, 8)
    
    cmp %r8, %r10
    je .Lno_swap
    
    xor %r9, %r9
.Lswap_loop:
    cmp %rdi, %r9
    jge .Lswap_done
    
    mov %r8, %r11
    imul %rdi, %r11
    add %r9, %r11
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r9, %rax
    
    movsd (%rsi, %r11, 8), %xmm0
    movsd (%rsi, %rax, 8), %xmm1
    movsd %xmm0, (%rsi, %rax, 8)
    movsd %xmm1, (%rsi, %r11, 8)
    
    add $1, %r9
    jmp .Lswap_loop
    
.Lswap_done:
.Lno_swap:
    
    mov %r8, %r9
    imul %rdi, %r9
    add %r8, %r9
    movsd (%rsi, %r9, 8), %xmm5
    
    mov %r8, %r9
    add $1, %r9
    
.Ldivide_loop:
    cmp %rdi, %r9
    jge .Ldivide_done
    
    mov %r9, %r11
    imul %rdi, %r11
    add %r8, %r11
    
    movsd (%rsi, %r11, 8), %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (%rsi, %r11, 8)
    
    add $1, %r9
    jmp .Ldivide_loop
    
.Ldivide_done:
    
    mov %r8, %r9
    add $1, %r9
    
.Lupdate_rows_loop:
    cmp %rdi, %r9
    jge .Lupdate_rows_done
    
    mov %r9, %r11
    imul %rdi, %r11
    add %r8, %r11
    movsd (%rsi, %r11, 8), %xmm6
    
    mov %r8, %rcx
    add $1, %rcx
    
.Lupdate_cols_loop:
    cmp %rdi, %rcx
    jge .Lupdate_cols_done
    
    mov %r8, %r11
    imul %rdi, %r11
    add %rcx, %r11
    
    mov %r9, %rax
    imul %rdi, %rax
    add %rcx, %rax
    
    movsd (%rsi, %r11, 8), %xmm0
    movsd (%rsi, %rax, 8), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm6, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, (%rsi, %rax, 8)
    
    add $1, %rcx
    jmp .Lupdate_cols_loop
    
.Lupdate_cols_done:
    add $1, %r9
    jmp .Lupdate_rows_loop
    
.Lupdate_rows_done:
    jmp .Lnext_column
    
.Lzero_pivot:
    mov -8(%rbp), %rax
    cmp $-1, %rax
    jne .Lnext_column
    mov %r8, -8(%rbp)
    
.Lnext_column:
    add $1, %r8
    jmp .Lcolumn_loop
    
.Ldone_columns:
    mov -8(%rbp), %rax
    cmp $-1, %rax
    je .Lno_zero_column
    add $1, %rax
    jmp .Ldone
    
.Lno_zero_column:
    xor %rax, %rax
    
.Ldone:
    add $16, %rsp
    pop %rbp
    ret
    
.Lreturn_zero:
    xor %rax, %rax
    ret
