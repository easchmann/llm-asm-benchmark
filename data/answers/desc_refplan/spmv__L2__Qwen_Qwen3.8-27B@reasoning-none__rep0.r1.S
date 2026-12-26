    .section .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y is at 8(%rsp) on entry

    # We need to use only caller-saved registers or preserve callee-saved ones.
    # Callee-saved: rbx, rbp, r12, r13, r14, r15, rsp
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm15

    # Let's plan register usage:
    # rdi = nrows (outer loop counter)
    # rdx = rowptr pointer (advance by 8 each row)
    # r10 = y pointer (caller-saved, safe to use)
    # r8  = val pointer (caller-saved)
    # r9  = x pointer (caller-saved)
    # rcx = col pointer (caller-saved)
    # rsi = ncols (not really needed for this algorithm, but it's caller-saved)
    
    # Inner loop registers:
    # rax = k (current nonzero index)
    # r11 = rowptr[i+1] (end of inner loop) - caller-saved
    # r12 = col_index - WAIT, r12 is callee-saved! Cannot use.
    # r13 = temp for val pointer - WAIT, r13 is callee-saved! Cannot use.
    # r14 = temp for x pointer - WAIT, r14 is callee-saved! Cannot use.

    # So we must use only: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # And xmm registers.

    # Let's re-plan:
    # Outer loop:
    # rdi = row index / counter
    # rdx = rowptr + 8*i
    # r10 = y + 8*i
    # r11 = end of inner loop (rowptr[i+1])
    
    # Inner loop:
    # rax = k (current index)
    # rcx = col pointer (base)
    # r8  = val pointer (base)
    # r9  = x pointer (base)
    
    # For col[k]:
    # We need to compute address: rcx + 8*k
    # We can use lea with rax
    # Then load the index into a register.
    # Let's use r11 for the column index? No, r11 is used for end.
    # We need a temporary for the column index.
    # Available caller-saved integer regs: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # rdi: outer counter
    # rdx: rowptr ptr
    # r10: y ptr
    # r11: inner end
    # rax: k
    # rsi: could use? rsi is ncols, but we don't need ncols in the loop.
    #      But rsi is caller-saved, so we can destroy it if we don't need it later.
    #      Wait, rsi is an input argument. But we don't use it after setup?
    #      Actually, we don't use ncols at all in the computation.
    #      So we can use rsi as a temporary.
    
    # Let's use:
    # rsi = column index (col[k])
    # Then address for val: r8 + 8*k -> use rax
    # Address for x: r9 + 8*col_index -> use rsi
    
    # Steps:
    # 1. Load y ptr from stack to r10
    # 2. Outer loop setup: rdi = nrows, rdx = rowptr
    # 3. row_loop:
    #    - Load rowptr[i] into rax (k start)
    #    - Load rowptr[i+1] into r11 (k end)
    #    - xorpd %xmm0, %xmm0 (sum = 0)
    #    - inner_loop:
    #      - cmp rax, r11
    #      - je inner_done
    #      - Load col[k]: lea (%rcx, %rax, 8), %rsi; movq (%rsi), %rsi
    #      - Load val[k]: movsd 8*(%r8, ... wait, val is double*, so 8 bytes per element.
    #                     Address: r8 + 8*k. Use lea (%r8, %rax, 8), %rsi? No, rsi is used.
    #                     Let's use a different approach.
    #                     
    # Let's re-allocate:
    # rax = k
    # r11 = end
    # rsi = col_index (temporary)
    # rcx = col base
    # r8  = val base
    # r9  = x base
    # rdx = rowptr ptr
    # r10 = y ptr
    # rdi = row counter
    
    # To load val[k]:
    # Address = r8 + 8*k
    # We can use lea (%r8, %rax, 8), %r11? No, r11 is end.
    # We can just do: movsd (%r8, %rax, 8), %xmm1
    # Since val is double*, %rax, 8 works if %rax is the index.
    
    # To load col[k]:
    # Address = rcx + 8*k
    # movq (%rcx, %rax, 8), %rsi
    # Now rsi = col_index
    
    # To load x[col_index]:
    # Address = r9 + 8*rsi
    # movsd (%r9, %rsi, 8), %xmm2
    
    # This works! No extra temp registers needed for addresses.

    movq 8(%rsp), %r10

    # rdi = nrows
    # rdx = rowptr
    # r10 = y

    row_loop:
        # Load rowptr[i] into rax
        movq (%rdx), %rax
        # Load rowptr[i+1] into r11
        movq 8(%rdx), %r11
        
        # Initialize sum
        xorpd %xmm0, %xmm0
        
        inner_loop:
            cmpq %r11, %rax
            je inner_done
            
            # col_index = col[k]
            movq (%rcx, %rax, 8), %rsi
            
            # v = val[k]
            movsd (%r8, %rax, 8), %xmm1
            
            # x_val = x[col_index]
            movsd (%r9, %rsi, 8), %xmm2
            
            # sum += v * x_val
            mulsd %xmm2, %xmm1
            addsd %xmm1, %xmm0
            
            incq %rax
            jmp inner_loop
        
        inner_done:
            # Store sum to y[i]
            movsd %xmm0, (%r10)
            
            # Advance pointers
            addq $8, %rdx
            addq $8, %r10
            decq %rdi
            jg row_loop
            
    ret

    .size spmv, .-spmv
