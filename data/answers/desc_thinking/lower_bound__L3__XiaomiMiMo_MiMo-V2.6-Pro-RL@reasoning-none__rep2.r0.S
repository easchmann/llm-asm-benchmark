.text
.globl lower_bound
.type lower_bound, @function

# Arguments:
# rdi: n (number of elements in sorted)
# rsi: sorted (pointer to sorted array)
# rdx: q (number of keys)
# rcx: keys (pointer to keys array)
# r8:  idx (pointer to output index array)

lower_bound:
    # Handle empty keys case
    testq %rdx, %rdx
    jz .L_done

    # Save callee-saved registers if necessary (none used strictly, but cleaner to stick to volatile if possible)
    # We will use: rax, rbx, r10, r11 (volatile) or simple registers.
    
    # Precompute the byte size of n elements to detect end of vector loops
    # n * 8
    movq %rdi, %r10
    shlq $3, %r10          # r10 = n * 8 (byte length of sorted array)

.L_key_loop:
    # Load current key
    movq (%rcx), %r11      # r11 = key
    addq $8, %rcx          # keys++

    # Lower bound binary search
    # lo = 0, hi = n
    # We operate on byte offsets for simplicity in the loop, then divide by 8 at the end.
    xorq %rax, %rax        # rax = lo (byte offset 0)
    movq %r10, %rbx        # rbx = hi (byte offset n*8)

    # Check if key is greater than or equal to all elements
    # If key > sorted[n-1], answer is n (rbx/8)
    movq -8(%rsi, %rdi, 8), %r10 # r10 = sorted[n-1]
    cmpq %r10, %r11
    jg .L_result_hi

    # Check if key is less than all elements (handle empty logic gracefully)
    # If key < sorted[0], answer is 0
    movq (%rsi), %r10
    cmpq %r10, %r11
    jl .L_result_zero

.L_bin_loop:
    # Calculate mid = (lo + hi) / 2
    # Internally: lo and hi are byte offsets, so mid is byte offset.
    movq %rax, %r9
    addq %rbx, %r9
    shrq $1, %r9           # r9 = mid_byte_offset

    # Compare key with sorted[mid_index]
    movq (%rsi, %r9), %r10 # r10 = sorted[mid]
    
    # Lower bound condition: sorted[mid] >= key
    # If true, search left (hi = mid), else search right (lo = mid + 8)
    cmpq %r11, %r10        # cmp key, sorted[mid]
    jge .L_move_hi
    
    # sorted[mid] < key => lo = mid + 8
    leaq 8(%r9), %rax
    jmp .L_loop_check

.L_move_hi:
    # sorted[mid] >= key => hi = mid
    movq %r9, %rbx

.L_loop_check:
    # Check if lo < hi
    cmpq %rbx, %rax
    jb .L_bin_loop

.L_result_lo:
    # lo is the byte offset of the answer. Convert to index (divide by 8).
    shrq $3, %rax
    movq %rax, (%r8)
    jmp .L_next_key

.L_result_hi:
    # hi is n*8, convert to index is simply n
    shrq $3, %rbx
    movq %rbx, (%r8)
    jmp .L_next_key

.L_result_zero:
    movq $0, (%r8)

.L_next_key:
    # Restore n*8 to r10 (was clobbered by comparisons)
    movq %rdi, %r10
    shlq $3, %r10

    # Advance output pointer
    addq $8, %r8           # idx++
    
    # Decrement q counter
    decq %rdx
    jnz .L_key_loop

.L_done:
    ret

.size lower_bound, .-lower_bound
