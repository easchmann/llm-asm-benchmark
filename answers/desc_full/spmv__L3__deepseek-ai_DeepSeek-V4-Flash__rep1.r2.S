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
#   stack: y (at rsp+8 after call, but after push rbp it's at 16(%rbp))

spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # save arguments in callee-saved registers
    mov %rdi, %r12          # nrows
    mov %rsi, %r13          # ncols (unused, but keep)
    mov %rdx, %r14          # rowptr
    mov %rcx, %r15          # col
    mov %r8, %rbx           # val
    mov %r9, %rcx           # x
    mov 16(%rbp), %rdx      # y  (since rbp set after push, 16(%rbp) = y)

    # Zero out y vector
    xor %eax, %eax
    test %r12, %r12
    jz .done
    mov %rdx, %rdi
    mov %r12, %rsi
    xor %eax, %eax
.zero_loop:
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    cmp %rsi, %rax
    jl .zero_loop

    # Main loop over rows
    xor %r11, %r11          # row index (i)
.row_loop:
    cmp %r12, %r11
    jge .done

    # Get row boundaries
    mov (%r14,%r11,8), %rsi     # rowptr[i]
    mov %rsi, %rdi              # save start
    inc %r11
    mov (%r14,%r11,8), %r8      # rowptr[i+1]
    
    cmp %rdi, %r8
    je .next_row                 # skip if empty row (y already zeroed)

    # row dot product
    xorps %xmm0, %xmm0          # accumulator
    mov %rdi, %r9               # k = rowptr[i]
    
.entry_loop:
    cmp %r8, %r9
    jge .store_result
    
    # col[k]
    mov (%r15,%r9,8), %rax
    # val[k]  
    movsd (%rbx,%r9,8), %xmm1
    # x[col[k]]
    movsd (%rcx,%rax,8), %xmm2
    
    # multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .entry_loop

.store_result:
    # r11 is already incremented, so y[i-1] is at (r11-1)*8
    movsd %xmm0, -8(%rdx,%r11,8)  # y[r11-1] = result

.next_row:
    jmp .row_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
