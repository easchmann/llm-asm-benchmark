.globl lower_bound
lower_bound:
    push rbx
    push rbp

    mov rbx, rsi              # rbx = sorted
    mov rax, rdi
    shl rax, 3                # rax = n * 8
    lea rbp, [rbx + rax]      # rbp = sorted_end (hi_ptr for any search)

    mov rax, rcx              # rax = keys
    mov rcx, r8               # rcx = idx
    mov r8, rdx               # r8 = q

outer_loop:
    mov rdx, [rax]            # rdx = current key
    mov r9, rbx               # r9 = lo_ptr
binary_search:
    cmp r9, rbp
    jge bs_done

    mov rdi, rbp
    sub rdi, r9
    shr rdi, 4                # (hi-lo)/2 elements = distance/16
    lea rdi, [r9 + rdi*8]     # mid_ptr

    cmp [rdi], rdx
    jl lo_update              # sorted[mid] < key  -> lo = mid+1

    mov rbp, rdi              # hi = mid
    jmp binary_search

lo_update:
    lea r9, [rdi + 8]         # lo = mid + 1
    jmp binary_search

bs_done:
    mov rdi, r9
    sub rdi, rbx
    shr rdi, 3                # convert byte offset to index
    mov [rcx], rdi

    add rax, 8
    add rcx, 8
    dec r8
    jnz outer_loop

    pop rbp
    pop rbx
    ret
