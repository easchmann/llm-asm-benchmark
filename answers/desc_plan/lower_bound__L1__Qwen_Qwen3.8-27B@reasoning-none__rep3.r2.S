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

    # Compare sorted[mid] with key (signed)
    cmp %rax, %r8
    jae .Lbs_hi         # if sorted[mid] >= key, hi = mid

    # lo = mid + 1
    add %r11, %r9
    add $1, %r9
    jmp .Lbs

.Lbs_hi:
    # hi = mid
    mov %r11, %r10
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
