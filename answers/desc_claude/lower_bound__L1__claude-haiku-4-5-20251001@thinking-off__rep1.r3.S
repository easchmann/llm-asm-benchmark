.globl lower_bound

lower_bound:
    test %rdx, %rdx
    jz .done
    
    xor %r9, %r9            # query index
    
.query_loop:
    cmp %rdx, %r9
    jge .done
    
    movq (%rcx, %r9, 8), %rax  # rax = keys[t]
    xor %r10, %r10          # r10 = left
    mov %rdi, %r11          # r11 = right
    
.binary_search:
    cmp %r11, %r10
    jge .found_idx
    
    # Calculate mid using rcx and rdx (both caller-saved, safe to clobber)
    mov %r10, %rcx          # rcx = left
    add %r11, %rcx          # rcx = left + right
    shr $1, %rcx            # rcx = mid
    
    # Load sorted[mid] into rdx
    movq (%rsi, %rcx, 8), %rdx # rdx = sorted[mid]
    
    # Compare sorted[mid] with keys[t]
    cmp %rax, %rdx
    jl .search_right
    
    # sorted[mid] >= keys[t], search left
    mov %rcx, %r11          # right = mid
    jmp .binary_search
    
.search_right:
    # sorted[mid] < keys[t], search right
    lea 1(%rcx), %r10       # left = mid + 1
    jmp .binary_search
    
.found_idx:
    # r10 contains the answer
    movq %r10, (%r8, %r9, 8)   # idx[t] = r10
    
    inc %r9
    jmp .query_loop
    
.done:
    ret
