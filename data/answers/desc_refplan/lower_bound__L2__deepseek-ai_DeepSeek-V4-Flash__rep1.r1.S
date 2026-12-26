.globl lower_bound

lower_bound:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq %rdx, %rdx
    je .L_done

.L_key_loop:
    // load current key
    movq (%rcx), %r10

    // binary search: lo = r11, hi = rax
    xorl %r11d, %r11d        // lo = 0
    movq %rdi, %rax          // hi = n

.L_bsearch:
    cmpq %rax, %r11
    jge .L_store_result      // lo >= hi, done

    // mid = (lo + hi) >> 1
    movq %r11, %r9
    addq %rax, %r9
    shrq %r9                 // mid

    // compare sorted[mid] with key
    movq (%rsi,%r9,8), %r12
    cmpq %r10, %r12
    jl .L_go_right
    // sorted[mid] >= key → hi = mid
    movq %r9, %rax
    jmp .L_bsearch

.L_go_right:
    // sorted[mid] < key → lo = mid + 1
    leaq 1(%r9), %r11
    jmp .L_bsearch

.L_store_result:
    // store lo to idx and advance to next key
    movq %r11, (%r8)
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jne .L_key_loop

.L_done:
    ret
