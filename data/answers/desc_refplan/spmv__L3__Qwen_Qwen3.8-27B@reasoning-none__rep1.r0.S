    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (System V ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y (seventh argument, on stack)

    # Load y pointer from stack into r10
    movq    8(%rsp), %r10

    # Save rowptr pointer and y pointer; use rdi as row counter
    # rdx = rowptr (advance by 8 per row)
    # r10 = y (advance by 8 per row)
    # rdi = nrows (decrement per row)

row_loop:
    testq   %rdi, %rdi
    je      done

    # Load current row start and end
    # rowptr[i] is at rdx, rowptr[i+1] is at rdx+8
    movq    (%rdx), %rax          # rax = k = rowptr[i]
    movq    8(%rdx), %rsi         # rsi = end = rowptr[i+1]

    # Initialize sum to 0.0
    xorpd   %xmm0, %xmm0          # sum = 0.0

    # Inner loop: accumulate val[k] * x[col[k]] for k in [rax, rsi)
inner_loop:
    cmpq    %rax, %rsi
    je      store_y

    # Load column index: col[k] where k is in rax
    # col is in rcx, col[k] = *(rcx + 8*rax)
    movq    (%rcx,%rax,8), %r11   # r11 = col[k]

    # Load val[k]: val is in r8, val[k] = *(r8 + 8*rax)
    movsd   (%r8,%rax,8), %xmm1   # xmm1 = val[k]

    # Load x[col[k]]: x is in r9, x[r11] = *(r9 + 8*r11)
    movsd   (%r9,%r11,8), %xmm1   # xmm1 = x[col[k]] -- wait, this overwrites

    # Let me redo: need val[k] * x[col[k]]
    # Load x[col[k]] into xmm1 first, then multiply by val[k]
    movsd   (%r9,%r11,8), %xmm1   # xmm1 = x[col[k]]
    # Now load val[k] and multiply
    # But we need to multiply xmm1 by val[k]
    # Let's reload val[k] into a temporary
    # Actually, let me restructure:
    #   movsd val[k] into xmm1
    #   movsd x[col[k]] into xmm2 (or another register)
    #   mulsd xmm2, xmm1
    #   addsd xmm1, xmm0

    # Let me redo this properly
    # Reload: 
    #   r11 = col[k]
    #   Load x[r11] into xmm1
    #   Load val[k] into xmm2
    #   mulsd xmm2, xmm1  -> xmm1 = val[k] * x[col[k]]
    #   addsd xmm1, xmm0  -> xmm0 += product

    # I already loaded r11 and xmm1 (x[col[k]]). Now load val[k] into xmm2.
    movsd   (%r8,%rax,8), %xmm2   # xmm2 = val[k]
    mulsd   %xmm2, %xmm1          # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0          # xmm0 += product

    incq    %rax                  # k++
    jmp     inner_loop

store_y:
    # Store sum to y[i]
    movsd   %xmm0, (%r10)

    # Advance rowptr and y pointers
    addq    $8, %rdx
    addq    $8, %r10

    # Decrement row counter
    decq    %rdi

    jmp     row_loop

done:
    ret

    .size spmv, .-spmv
