.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = sorted
#   %rdx = q
#   %rcx = keys
#   %r8  = idx

lower_bound:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Now:
    # original args were pushed; let's reload them from the stack
    # Actually, it's easier to just save them in callee-saved registers first.
    
    # Let me restructure: save original args into callee-saved regs before clobbering.
    
    # Let me redo this more carefully.

    # I'll pop and re-save in a cleaner way.
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp

    # Let me start over with a cleaner approach.
    # Actually the above is a mess. Let me just write it properly.

    # Redo: We need to save n, sorted, q, keys, idx.
    # Move them to callee-saved registers.

    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

    # Let's use:
    # %r12 = n
    # %r13 = sorted
    # %r14 = q
    # %r15 = keys
    # %rbp = idx (we saved rbp already)

    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # sorted
    movq    %rdx, %r14    # q
    movq    %rcx, %r15    # keys
    movq    %r8,  %rbp    # idx

    # Now process each query t from 0 to q-1
    # for t = 0; t < q; t++:
    #   perform binary search on sorted[0..n-1] for keys[t]
    #   idx[t] = result

    # t = 0
    xorq    %rax, %rax    # t = 0 (using %rax as loop counter t)

.Louter_loop:
    cmpq    %rax, %r14
    jge     .Ldone        # if t >= q, done

    # keys[t]
    leaq    (%r15,%rax,8), %rdi   # &keys[t]
    movq    (%rdi), %rsi          # target = keys[t]

    # Binary search: find smallest i in [0, n] such that i == n or sorted[i] >= target
    # lo = 0, hi = n
    xorq    %rcx, %rcx            # lo = 0
    movq    %r12, %rdx            # hi = n

.Lbin_search:
    # while lo < hi:
    cmpq    %rcx, %rdx
    jge     .Lbin_search_done     # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    leaq    (%rcx,%rdx), %rax     # hmm, we need (lo+hi)/2 but avoid overflow. Since n fits in long, and lo<=hi<=n, lo+hi <= 2n which fits in 64-bit for reasonable n. But to be safe: mid = lo + (hi-lo)/2
    # Let's do: mid = lo + (hi - lo) >> 1
    subq    %rcx, %rdx            # hi - lo
    shrq    $1, %rdx              # (hi - lo) / 2
    addq    %rcx, %rdx            # lo + (hi-lo)/2 = mid

    # sorted[mid]
    leaq    (%r13,%rdx,8), %r8    # &sorted[mid]
    movq    (%r8), %r9            # sorted[mid]

    # if sorted[mid] >= target: hi = mid
    # else: lo = mid + 1

    cmpq    %rsi, %r9             # compare target with sorted[mid]
    jge     .Lgo_hi               # if target <= sorted[mid], i.e., sorted[mid] >= target
    # else sorted[mid] < target
    addq    $1, %rdx              # lo = mid + 1
    movq    %rdx, %rcx
    jmp     .Lbin_search

.Lgo_hi:
    movq    %rdx, %rdx            # hi = mid
    # Actually hi is in %rdx, and mid is in %rdx, so hi = mid means we just keep %rdx as is? No.
    # Wait: hi = mid, and mid is currently in %rdx. So hi = %rdx (already mid). 
    # But we need to set hi = mid, which is what %rdx holds. So just keep it.
    jmp     .Lbin_search

.Lbin_search_done:
    # result = lo = %rcx
    movq    %rcx, (%rbp,%rax,8)   # idx[t] = lo

    incq    %rax
    jmp     .Louter_loop

.Ldone:
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size lower_bound, .-lower_bound
