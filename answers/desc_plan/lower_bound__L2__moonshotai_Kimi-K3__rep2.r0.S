    .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V AMD64 arguments:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register map:
#   rdi : n (read-only, copied per query to reinitialize count)
#   rsi : sorted base (read-only; also origin of the result index)
#   rdx : keys_end = keys + 8*q (computed once)
#   rcx : cursor over keys
#   r8  : cursor over idx (write only)
#   r9  : current key
#   rax : window base pointer; result = (rax - rsi) >> 3
#   r10 : window length (count)
#   r11 : half = count >> 1
#   rbx : mid+1 pointer (callee-saved: pushed/popped)
#
# For each key, a branchless binary search maintains the window
# [base, base + count) over sorted.  "Go right" happens exactly when
# sorted[mid] < key (signed), so duplicates resolve to the leftmost
# qualifying index:
#   idx[t] = min { i in [0,n] : i = n or sorted[i] >= key[t] }.
#
# Both loops are bottom-tested, which is valid because n >= 1 and
# q >= 1 are guaranteed by the contract.

lower_bound:
    pushq   %rbx                    # save the one callee-saved register

    leaq    (%rcx,%rdx,8), %rdx     # rdx = keys_end = keys + 8*q

.Louter:
    movq    (%rcx), %r9             # r9 = key
    movq    %rsi, %rax              # rax = base = sorted
    movq    %rdi, %r10              # r10 = count = n

.Linner:
    movq    %r10, %r11
    shrq    $1, %r11                # r11 = half = count >> 1
    leaq    8(%rax,%r11,8), %rbx    # rbx = &sorted[mid] + 8 = "mid+1"
    subq    %r11, %r10
    leaq    -1(%r10), %r10          # r10 = count - half - 1 (go-right len)
    cmpq    (%rax,%r11,8), %r9      # flags from key - sorted[mid]
    cmovgq  %rbx, %rax              # key > sorted[mid]  -> base = mid+1
    cmovleq %r11, %r10              # key <= sorted[mid] -> count = half
    testq   %r10, %r10
    jne     .Linner

    subq    %rsi, %rax              # byte offset of base from sorted
    sarq    $3, %rax                # convert to element index
    movq    %rax, (%r8)             # *idx_cursor = result

    addq    $8, %rcx                # advance keys cursor
    addq    $8, %r8                 # advance idx cursor
    cmpq    %rcx, %rdx
    jne     .Louter                 # loop while cursor != keys_end

    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
