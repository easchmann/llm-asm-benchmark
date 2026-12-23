.text
.global spmv
.type spmv, @function

spmv:
    # Load y (7th argument) from stack before pushing rbx
    mov 8(%rsp), %r10          # y cursor

    # Save callee-saved register rbx for rowptr cursor
    push %rbx

    # Register assignment:
    # %rdi = nrows (row counter)
    # %rsi = ncols (unused, will be overwritten)
    # %rdx = rowptr base (initially), later val_ptr
    # %rcx = col base
    # %r8  = val base
    # %r9  = x base
    # %r10 = y cursor
    # %rbx = rowptr cursor
    # %r11 = temporary column index
    # %rax = start index / col_ptr
    # %xmm0 = accumulator

    # Move rowptr base to rbx (rowptr cursor), freeing rdx for val_ptr
    mov %rdx, %rbx

    test %rdi, %rdi
    jle .Lend

.Lrow_loop:
    # Load start and end indices for this row
    mov (%rbx), %rax           # start = rowptr[i]
    mov 8(%rbx), %rsi          # end   = rowptr[i+1]
    add $8, %rbx               # advance rowptr cursor

    # Convert indices to byte pointers
    lea (%r8, %rax, 8), %rdx   # val_ptr = val + start*8
    lea (%rcx, %rax, 8), %rax  # col_ptr = col + start*8 (reuse rax)
    lea (%r8, %rsi, 8), %rsi   # end_ptr = val + end*8 (reuse rsi)

    xorpd %xmm0, %xmm0         # sum = 0.0

    # Check for empty row (val_ptr == end_ptr)
    cmp %rdx, %rsi
    je .Lstore

.Linner_loop:
    movsd (%rdx), %xmm1        # val[j]
    mov (%rax), %r11           # col[j]
    movsd (%r9, %r11, 8), %xmm2 # x[col[j]]
    mulsd %xmm2, %xmm1         # val[j] * x[col[j]]
    addsd %xmm1, %xmm0         # sum += ...
    add $8, %rdx               # advance val_ptr
    add $8, %rax               # advance col_ptr
    cmp %rdx, %rsi             # compare val_ptr with end_ptr
    jne .Linner_loop

.Lstore:
    movsd %xmm0, (%r10)        # y[i] = sum
    add $8, %r10               # advance y cursor
    dec %rdi
    jnz .Lrow_loop

.Lend:
    pop %rbx
    ret
