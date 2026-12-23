.globl lower_bound
lower_bound:
    pushq %rbx
    pushq %rbp

    movq %rsi, %rbx              # rbx = sorted
    movq %rdi, %rax
    shlq $3, %rax                # rax = n * 8
    leaq (%rbx,%rax), %rbp       # rbp = sorted_end

    movq %rcx, %rax              # rax = keys
    movq %r8, %rcx               # rcx = idx
    movq %rdx, %r8               # r8 = q

outer_loop:
    movq (%rax), %rdx            # rdx = current key
    movq %rbx, %r9               # r9 = lo_ptr
binary_search:
    cmpq %rbp, %r9
    jge bs_done

    movq %rbp, %rdi
    subq %r9, %rdi
    shrq $4, %rdi                # (hi-lo)/2 elements = distance/16
    leaq (%r9,%rdi,8), %rdi      # mid_ptr

    cmpq %rdx, (%rdi)
    jl lo_update                 # sorted[mid] < key  -> lo = mid+1

    movq %rdi, %rbp              # hi = mid
    jmp binary_search

lo_update:
    leaq 8(%rdi), %r9            # lo = mid + 1
    jmp binary_search

bs_done:
    movq %r9, %rdi
    subq %rbx, %rdi
    shrq $3, %rdi                # byte offset to index
    movq %rdi, (%rcx)

    addq $8, %rax
    addq $8, %rcx
    decq %r8
    jnz outer_loop

    popq %rbp
    popq %rbx
    ret
