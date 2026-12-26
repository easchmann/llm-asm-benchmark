.intel_syntax noprefix

.globl lower_bound
lower_bound:
    push r12
    push r13
    push r14
    push r15

    mov r12, rsi              # r12 = sorted
    mov r13, rcx              # r13 = keys
    mov r14, r8               # r14 = idx
    mov r15, rdx              # r15 = q

    shl rdi, 3                # rdi = n * 8
    lea rdi, [r12 + rdi]      # rdi = sorted_end (hi_ptr for any search)

outer_loop:
    mov rax, [r13]            # rax = current key
    mov rbx, r12              # rbx = lo_ptr
binary_search:
    cmp rbx, rdi
    jge bs_done

    mov rsi, rdi
    sub rsi, rbx              # rsi = hi_ptr - lo_ptr (in bytes)
    shr rsi, 4                # (hi-lo)/2 elements => (hi-lo)/16 bytes offset of mid from lo
    shl rsi, 3                # to bytes
    and rsi, -8               # align to 8 just in case (should already be aligned)
    
    mov rsi, rdi
    sub rsi, rbx
    shr rsi, 1                # (hi - lo)/2 in bytes? No, this is distance/2 in bytes
    # Correcting: we want mid_ptr = lo + ((hi - lo)/2 in elements)*8
    #             = lo + (hi - lo)/2*8? No.
    #             = lo + (hi - lo)/2 (in bytes is (hi_ptr - lo_ptr)/2 rounded down).
    # Since byte distances are multiples of 8 (or 16), dividing by 2 gives multiples of 4.
    # We need to snap down to multiple of 8.

    # Simpler: use index arithmetic
    mov rsi, rdi
    sub rsi, rbx              # rsi = (hi - lo) in bytes
    shr rsi, 4                # (hi - lo) elements / 2
    lea rsi, [rbx + rsi*8]    # mid_ptr = lo_ptr + ((hi-lo)/2) * 8
    
    mov rsi, rdi
    sub rsi, rbx
    shr rsi, 1                # distance in bytes / 2
    and rsi, -8               # round down to nearest 8
    add rsi, rbx              # mid_ptr
    
    cmp [rsi], rax
    jge hi_update

    # sorted[mid] < key
    mov rbx, rsi
    add rbx, 8                # lo = mid + 1
    jmp binary_search

hi_update:
    mov rdi, rsi              # hi = mid
    jmp binary_search

bs_done:
    # rdi = lo_ptr (wait, rbx is lo_ptr)
    mov rax, rbx
    sub rax, r12
    shr rax, 3                # convert byte offset to index
    mov [r14], rax

    add r13, 8
    add r14, 8
    dec r15
    jnz outer_loop

    pop r15
    pop r14
    pop r13
    pop r12
    ret
