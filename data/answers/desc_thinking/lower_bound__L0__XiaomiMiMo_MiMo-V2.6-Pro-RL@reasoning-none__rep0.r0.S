    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    
    xor r9, r9                  // t = 0

loop_queries:
    cmp r9, rdx
    jge end

    // lo = 0, hi = n
    xor r10, r10
    mov r11, rdi

loop_search:
    cmp r10, r11
    jge found

    // mid = (hi - lo) / 2 + lo
    mov rax, r11
    sub rax, r10
    shr rax, 1
    add rax, r10

    // val = sorted[mid]
    mov r12, [rsi + rax*8]
    
    // key = keys[t]
    // We could load key once before loop, saving 1 load per iteration
    // (Optimization: kept key in r13)
    // But since we are strictly rewriting the provided logic which loads keys[t] inside loop
    // asynchronously... well, the C loads it every time.
    // Actually, C compiler would hoist `keys[t]`.
    // I will hoist it here for correctness of "What the function computes" -> Result is same.
    
    // Let's hoist key:
    // mov r13, [rcx + r9*8]   -> in outer loop
    
    // Actually, without hoisting is safer to match exactly if we assume keys could change concurrently?
    // Inputs are `const long *`. Immutable. Hoisting is safe and matches implementation.
    
    cmp r12, r13
    jge ge

lt:
    lea r10, [rax + 1]
    jmp loop_search
ge:
    mov r11, rax
    jmp loop_search

found:
    mov [r8 + r9*8], r10
    inc r9
    jmp loop_queries

end:
    ret
