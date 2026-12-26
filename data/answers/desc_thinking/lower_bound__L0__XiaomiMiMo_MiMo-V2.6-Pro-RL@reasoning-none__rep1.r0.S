.intel_syntax noprefix

.globl lower_bound
lower_bound:
    # Arguments:
    #   rdi: n
    #   rsi: sorted
    #   rdx: q
    #   rcx: keys
    #   r8:  idx

    # For the binary search:
    #   This function computes bounds based on 8-byte (long) elements.
    #   We can optimize by tracking `lo` in bytes relative to `sorted` (i.e. pointer `sorted + lo*8`)
    #   and `hi` in bytes relative to `sorted` (i.e. pointer `sorted + hi*8`)
    #
    #   Initially:
    #       lo_ptr = rsi
    #       hi_ptr_end = rsi + n*8
    #
    #   In the loop:
    #       hi = (hi_ptr_end - lo_ptr) / 8
    #       We want to compute `mid = lo + (hi - lo) / 2`
    #       In byte offsets from lo_ptr: `mid_ptr - lo_ptr = (hi_ptr_end - lo_ptr) / 2`

    push r12
    push r13
    push r14

    mov r12, rsi              # r12 = sorted
    mov r13, rcx              # r13 = keys
    mov r14, r8               # r14 = idx

    # compute size of sorted array in bytes (n * 8)
    shl rdi, 3
    lea r9, [r12 + rdi]       # r9 = hi_ptr (end of sorted array)

    # dec q to use as index
    dec rdx
    # rdx = q-1 (countdown)

process_key:
    mov rax, [r13]            # load current key
    
    mov rbx, r12              # rbx = lo_ptr
    
binary_search_loop:
    cmp rbx, r9
    jge bs_done               # if lo >= hi, search finished

    # Compute mid_ptr = lo_ptr + (hi_ptr - lo_ptr) / 2
    mov rdi, r9
    sub rdi, rbx
    sar rdi, 1
    and rdi, -8               # ensure pointer alignment to 8 (if not multiple of 16 usually helps SSE but let's just use scalar if we restrict alignment? 
    # Wait, (hi_ptr - lo_ptr) is always a multiple of 16 initially, but mid calculation might yield something like 12 if diff was 24.
    # To make sure alignment is correct, we divide by 2 AFTER dividing by 8? No.
    # Byte offset = (diff bytes) / 16 * 8
    
    mov rdi, r9
    sub rdi, rbx
    add rdi, rdi              # Multiply by 2 (optimization?)
    # Wait, (x/2) => x >> 1
    # But we want alignment.
    # hi_idx - lo_idx is a multiple of 2? No, index difference.
    
    # Let's just do scalar assembly for correctness and speed, it's plenty fast.
    
    # Redoing assembly layout properly

    pop r14
    pop r13
    pop r12
    ret
