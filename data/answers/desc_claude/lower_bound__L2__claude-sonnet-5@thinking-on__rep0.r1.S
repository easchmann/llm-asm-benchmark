    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# Register usage inside the function:
#   rdi = n                (constant, used to reset "hi" each outer iteration)
#   rsi = sorted            (constant, base pointer for loads)
#   rcx = pointer into keys, advanced by 8 each outer iteration
#   r8  = pointer into idx, advanced by 8 each outer iteration
#   r9  = end pointer of keys array (keys + q*8)
#   rax = hi  (binary search upper bound)
#   rdx = lo  (binary search lower bound)
#   r10 = mid
#   r11 = sorted[mid] (scratch)
#
# All registers used are caller-saved per the SysV ABI, so no
# save/restore of callee-saved registers is required.

lower_bound:
    leaq    (%rcx,%rdx,8), %r9      # r9 = end of keys array (keys + q*8)

.outer_loop:
    cmpq    %r9, %rcx
    je      .done

    xorq    %rdx, %rdx              # lo = 0
    movq    %rdi, %rax               # hi = n

.bin_loop:
    cmpq    %rax, %rdx
    jge     .store

    leaq    (%rdx,%rax), %r10        # r10 = lo + hi
    sarq    $1, %r10                 # r10 = mid = (lo + hi) / 2

    movq    (%rsi,%r10,8), %r11      # r11 = sorted[mid]
    cmpq    (%rcx), %r11             # compare sorted[mid] with current key
    jl      .lo_up                   # if sorted[mid] < key, move lo up

    movq    %r10, %rax               # else hi = mid
    jmp     .bin_loop

.lo_up:
    leaq    1(%r10), %rdx            # lo = mid + 1
    jmp     .bin_loop

.store:
    movq    %rdx, (%r8)              # idx[t] = lo
    addq    $8, %rcx                 # advance keys pointer
    addq    $8, %r8                  # advance idx pointer
    jmp     .outer_loop

.done:
    ret

    .size lower_bound, . - lower_bound
