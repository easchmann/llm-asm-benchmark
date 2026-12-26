	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up pointers and counters in callee-saved registers
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = sorted base
    mov %rdx, %r14      # r14 = q (outer loop counter)
    mov %rcx, %r15      # r15 = keys pointer
    mov %r8, %rbx       # rbx = idx pointer

    # Outer loop: process q queries
    test %r14, %r14
    je .Ldone

.Louter:
    # Load current key
    mov (%r15), %rax    # rax = keys[t]

    # Binary search: lo = 0, hi = n
    xor %r9, %r9        # r9 = lo = 0
    mov %r12, %r10      # r10 = hi = n

.Lbs:
    cmp %r10, %r9
    jae .Lbs_done       # if lo >= hi, done

    # mid = lo + ((hi - lo) >> 1)
    mov %r10, %r11      # r11 = hi
    sub %r9, %r11       # r11 = hi - lo
    shr $1, %r11        # r11 = (hi - lo) >> 1
    add %r9, %r11       # r11 = lo + ((hi - lo) >> 1) = mid

    # Load sorted[mid]
    lea (%r13, %r11, 8), %rcx
    mov (%rcx), %r8     # r8 = sorted[mid]

    # Compare sorted[mid] with key (signed):
    # We want to check if sorted[mid] < key.
    # If sorted[mid] < key, then lo = mid + 1
    # Otherwise (sorted[mid] >= key), hi = mid
    
    # cmp %r8, %rax sets flags based on rax - r8
    # We want to branch if r8 < rax (i.e., sorted[mid] < key)
    # This is equivalent to jae (jump if above or equal) of (rax - r8) >= 0? 
    # No. Let's look at the condition for "lo = mid + 1":
    # It happens when sorted[mid] < key.
    # So we need to jump to "lo = mid + 1" if sorted[mid] < key.
    # cmp %r8, %rax -> EFLAGS reflect (rax - r8)
    # If r8 < rax, then (rax - r8) > 0.
    # The condition "r8 < rax" is the same as "rax > r8".
    # In AT&T syntax cmp src, dst means dst - src.
    # So cmp %r8, %rax means rax - r8.
    # If rax - r8 > 0, it means rax > r8.
    # We want to jump if r8 < rax (i.e. rax > r8).
    # The flag for "rax > r8" (signed) is JA/JB? No, it's signed.
    # If rax > r8 (signed), the flags indicate "above"? No, for signed it's "greater".
    # Let's use jge/jl carefully.
    
    # We want: if sorted[mid] < key (r8 < rax), then do lo = mid + 1.
    # r8 < rax (signed) is equivalent to rax > r8 (signed).
    # cmp %r8, %rax computes rax - r8.
    # If rax > r8 (signed), then the result is positive (or overflow handled).
    # The condition for "rax > r8" (signed) is JG (Jump if Greater).
    # Wait, cmp sets SF, OF. 
    # JG jumps if (SF != OF). This corresponds to dst > src in signed arithmetic.
    # Here dst = rax, src = r8.
    # So JG jumps if rax > r8 (signed).
    # This is exactly when sorted[mid] < key.
    
    cmp %r8, %rax
    jg .Lbs_lo_update   # if rax > r8 (key > sorted[mid]), then lo = mid + 1

    # Otherwise (sorted[mid] >= key), hi = mid
    mov %r11, %r10
    jmp .Lbs

.Lbs_lo_update:
    # lo = mid + 1
    add %r11, %r9
    add $1, %r9
    jmp .Lbs

.Lbs_done:
    # Result is in r9 (lo)
    mov %r9, (%rbx)

    # Advance pointers and decrement counter
    add $8, %r15
    add $8, %rbx
    dec %r14
    jnz .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

	.size lower_bound, .-lower_bound
