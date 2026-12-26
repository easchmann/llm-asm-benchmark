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
    lea     r9, [rcx + rdx*8]      # r9 = end of keys array (keys + q*8)

.outer_loop:
    cmp     rcx, r9
    je      .done

    xor     rdx, rdx               # lo = 0
    mov     rax, rdi                # hi = n

.bin_loop:
    cmp     rdx, rax
    jge     .store

    lea     r10, [rdx + rax]        # r10 = lo + hi
    sar     r10, 1                  # r10 = mid = (lo + hi) / 2

    mov     r11, [rsi + r10*8]      # r11 = sorted[mid]
    cmp     r11, [rcx]              # compare sorted[mid] with current key
    jl      .lo_up                  # if sorted[mid] < key, move lo up

    mov     rax, r10                # else hi = mid
    jmp     .bin_loop

.lo_up:
    lea     rdx, [r10 + 1]          # lo = mid + 1
    jmp     .bin_loop

.store:
    mov     [r8], rdx               # idx[t] = lo
    add     rcx, 8                  # advance keys pointer
    add     r8, 8                   # advance idx pointer
    jmp     .outer_loop

.done:
    ret

    .size lower_bound, . - lower_bound
