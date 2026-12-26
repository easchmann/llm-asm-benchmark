.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 ABI arguments:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# This implementation computes lower bounds using a galloping (exponential)
# search followed by a binary search. This approach is significantly faster
# than a standard binary search for sequential keys.

lower_bound:
    # Preserve callee-saved registers we intend to use
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Store all incoming arguments to their own registers immediately
    mov  r12,   rdi        # r12 = n
    mov  r13,   rsi        # r13 = sorted
    mov  r11,   rdx        # r11 = q
    mov  rax,   rcx        # rax = keys
    mov  r14,   r8         # r14 = idx (Output array)

    test r11, r11
    jz   .done

.scalar_loop:
    # Load current key
    mov  r15, [rax]        # r15 = key

    xor  rsi, rsi          # lo = 0
    mov  rdi, r12          # hi = n

    # --- Galloping phase ---
    # Find range [lo, hi) with size <= 32 where key might be
    mov  rcx, 32           # step = 32
    mov  rsi, 2            # First probe at index 2 (lo + step)

.gallop_loop:
    cmp  rsi, rdi
    jge  .gallop_done      # Probe >= hi -> binary search on tail

    cmp  r15, [r13 + rsi*8]
    jae  .gallop_cont      # key >= sorted[probe] -> expand search space upwards

    # key < sorted[probe] -> key is strictly before probe
    mov  rdi, rsi          # hi = probe
    jmp  .gallop_done

.gallop_cont:
    # Key is >= sorted[probe], so lower bound is > probe
    lea  rsi, [rsi + 1]    # lo = probe + 1
    
    # Increase step 
    add  rcx, rcx          # step *= 2
    lea  rsi, [rsi + rcx]  # probe = lo + step
    jmp  .gallop_loop

.gallop_done:
    # --- Binary search phase ---
    # Invariant: key is potentially in sorted[lo .. hi]
    # Note: lo < hi is guaranteed here if n >= 1 (or hi > lo if n > 0)
    test rdi, rdi
    jg   .bs_loop          # If hi > 0, start search
    jmp  .store            # If n=0, idx = 0

.bs_loop:
    mov  rdx, rdi
    sub  rdx, rsi          # len = hi - lo
    test rdx, rdx
    jz   .store            # hi == lo -> Done

    mov  rbx, rdx
    shr  rbx, 1            # mid_offset = len >> 1
    
    lea  rsi, [rsi + rbx]  # mid = lo + (len >> 1)

    cmp  r15, [r13 + rsi*8]
    jae  .bs_right         # key >= sorted[mid] -> search right half (inclusive of mid)

    # key < sorted[mid] -> search left half
    mov  rdi, rsi          # hi = mid
    jmp  .bs_loop

.bs_right:
    # Key is >= sorted[mid], so lower bound is > mid
    lea  rsi, [rsi + 1]    # lo = mid + 1
    jmp  .bs_loop

.store:
    # Per definition, idx = min { i : i = n or sorted[i] >= key }
    # When small(lo, hi) loop finishes, lo == hi.
    mov  [r14], rdi        # idx = hi (which is the result of the search)
    
    add  rax, 8            # next key
    add  r14, 8            # next idx
    dec  r11
    jnz  .scalar_loop

    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx

.done:
    ret

.section .note.GNU-stack,"",@progbits
