.section .text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# Arguments:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each t in [0, q):
#   idx[t] = min { i ∈ [0, n] : i == n or sorted[i] >= keys[t] }
#
# Uses a straightforward binary search per query.

lower_bound:
    # Preserve callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original parameters in callee-saved registers
    movq %rdi, %r14         # r14 = n
    movq %rsi, %r13         # r13 = sorted
    movq %rdx, %r15         # r15 = q
    movq %rcx, %rbx         # rbx = keys
    movq %r8,  %r12         # r12 = idx

    xorl %ebp, %ebp         # t = 0

.loop_t:
    cmpq %r15, %rbp         # if (t >= q) goto done
    jge .done

    movq (%rbx,%rbp,8), %rdi   # rdi = key = keys[t]

    # Binary search: low = 0, high = n
    xorl %esi, %esi         # low = 0
    movq %r14, %rdx         # high = n

.search_loop:
    cmpq %rdx, %rsi         # if (low >= high) exit
    jge .search_done

    # mid = low + (high - low) / 2
    movq %rdx, %rax
    subq %rsi, %rax
    shrq %rax
    addq %rsi, %rax         # rax = mid

    movq (%r13,%rax,8), %rcx    # rcx = sorted[mid]

    # if (sorted[mid] < key) low = mid + 1 else high = mid
    cmpq %rdi, %rcx         # compare key - sorted[mid]? Actually cmpq src,dst -> dst-src
    jl .lower_half          # if sorted[mid] < key
    jmp .upper_half

.lower_half:
    leaq 1(%rax), %rsi      # low = mid + 1
    jmp .search_loop

.upper_half:
    movq %rax, %rdx         # high = mid
    jmp .search_loop

.search_done:
    movq %rsi, (%r12,%rbp,8)    # idx[t] = low
    incq %rbp
    jmp .loop_t

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
