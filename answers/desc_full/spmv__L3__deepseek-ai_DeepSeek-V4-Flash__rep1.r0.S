.globl spmv
.text

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
#           const double *val, const double *x, double *y)
# Arguments:
#   rdi = nrows
#   rsi = ncols  
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   stack: y (at rsp+8)

spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    mov %rdi, %r12          # nrows 
    mov %rsi, %r13          # ncols
    mov %rdx, %r14          # rowptr
    mov %rcx, %r15          # col
    mov %r8, %rbx           # val
    mov %r9, %rcx           # x
    mov 16(%rbp), %rdx      # y (after pushes and sub)

    # Zero out y vector
    xor %eax, %eax
    test %r12, %r12
    jz .done
    lea (%rdx), %rdi
    mov %r12, %rcx
    xor %eax, %eax
.zero_loop:
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl .zero_loop

    # Main loop over rows
    xor %r11, %r11          # row index (i)
.row_loop:
    cmp %r12, %r11
    jge .done

    # Get row boundaries
    mov (%r14,%r11,8), %rsi     # rowptr[i]
    inc %r11
    mov (%r14,%r11,8), %rdi     # rowptr[i+1]
    
    cmp %rsi, %rdi
    je .next_row                 # skip if empty row

    # row dot product
    xorps %xmm0, %xmm0          # accumulator
    lea (%rsi), %r8             # k = rowptr[i]
    
.entry_loop:
    cmp %rdi, %r8
    jge .store_result
    
    # col[k]
    mov (%r15,%r8,8), %r9
    # val[k]  
    movsd (%rbx,%r8,8), %xmm1
    # x[col[k]]
    movsd (%rcx,%r9,8), %xmm2
    
    # multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .entry_loop

.store_result:
    movsd %xmm0, -8(%rdx,%r11,8)  # y[i-1] = result

.next_row:
    jmp .row_loop

.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
