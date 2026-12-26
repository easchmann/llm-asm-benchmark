.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Prologue: save callee-saved registers we will use
    pushq   %rbx            # save rbx (will hold keys)
    pushq   %r12            # save r12 (will hold loop counter t)
    pushq   %r13            # save r13 (will hold idx pointer)

    # Argument registers per System V AMD64 ABI:
    # RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx
    movq    %rdi, %r15      # %r15 = n (read-only)
    movq    %rsi, %r14      # %r14 = sorted (read-only)
    movq    %rdx, %r13      # %r13 = q (read-only)  [Note: we use r13 for q here, but we also need idx. Let's use r11 for q?]
    # Actually, we have 5 args. Let's map to callee-saved:
    # rbx = keys, r12 = t, r13 = idx, r14 = sorted, r15 = n.
    # q can stay in a caller-saved register like r11 since we don't call functions.
    # But we pushed r13 for idx. Let's redo mapping cleanly.

    # Let's use:
    # r15 = n
    # r14 = sorted
    # r13 = q
    # r12 = t (loop counter)
    # rbx = keys
    # rbp = idx? No, rbp is frame pointer usually. Use r11 for idx? r11 is caller-saved.
    # We already pushed rbx, r12, r13. We can use r13 for idx, and keep q in r11 (caller-saved).
    # But we moved rdx to r13 above. Let's fix.

    # Correct mapping after pushes:
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r14      # r14 = sorted
    movq    %rdx, %r11      # r11 = q (caller-saved, ok for leaf)
    movq    %rcx, %rbx      # rbx = keys
    movq    %r8, %r13       # r13 = idx
    xorq    %r12, %r12      # r12 = t = 0

.loop_t:
    cmpq    %r12, %r11      # compare t with q
    jge     .done           # if t >= q, exit

    movq    (%rbx,%r12,8), %rax   # rax = keys[t]
    xorq    %rsi, %rsi            # lo = 0
    movq    %r15, %rdx            # hi = n

.loop_bin:
    cmpq    %rsi, %rdx            # compare lo with hi
    jge     .bin_done             # if lo >= hi, binary search done

    movq    %rdx, %rcx
    subq    %rsi, %rcx            # rcx = hi - lo
    shrq    $1, %rcx              # rcx = (hi - lo) / 2
    addq    %rsi, %rcx            # rcx = mid = lo + (hi - lo)/2

    cmpq    %rax, (%r14,%rcx,8)   # compare key (rax) with sorted[mid]
    leaq    1(%rcx), %rdi         # rdi = mid + 1
    cmovl   %rdi, %rsi            # if sorted[mid] < key: lo = mid + 1
    cmovge  %rcx, %rdx            # else (sorted[mid] >= key): hi = mid
    jmp     .loop_bin

.bin_done:
    movq    %rsi, (%r13,%r12,8)   # idx[t] = lo
    incq    %r12                  # t++
    jmp     .loop_t

.done:
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.size lower_bound, .-lower_bound
