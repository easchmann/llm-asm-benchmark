    .text
    .globl lower_bound

    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # Args (System V):
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

lower_bound:
    # Save callee-saved registers we will use
    # We'll use: %r12 (lo), %r14 (n), %r15 (hi)
    # Also save %rbx, %r11 if we use them persistently? No, they are scratch.
    # But we need to save %r12, %r14, %r15 at least.
    
    pushq %r12
    pushq %r14
    pushq %r15

    # Map arguments to convenient registers
    movq %rdi, %r14        # %r14 = n
    # %rsi = sorted (unchanged)
    # %rdx = q
    # %rcx = keys (unchanged)
    # %r8  = idx (unchanged)
    
    # Outer loop index i starts at 0
    xorq %rdi, %rdi        # i = 0

    .Louter_loop:
    cmpq %rdx, %rdi        # if i >= q, exit
    jge .Lend

    # Load current key
    movq (%rcx, %rdi, 8), %rax   # %rax = keys[i]

    # Initialize binary search
    xorq %r12, %r12        # lo = 0
    movq %r14, %r15        # hi = n

    .Linner_loop:
    cmpq %r15, %r12        # if lo >= hi, exit inner
    jge .Linner_end

    # mid = lo + ((hi - lo) >> 1)
    # Calculate hi - lo
    movq %r15, %r11        # %r11 = hi
    subq %r12, %r11        # %r11 = hi - lo
    shrq $1, %r11          # %r11 = (hi - lo) / 2
    addq %r12, %r11        # %r11 = lo + (hi - lo) / 2 = mid

    # Load sorted[mid]
    movq (%rsi, %r11, 8), %rbx  # %rbx = sorted[mid]

    # Compare: if sorted[mid] < key, then lo = mid + 1
    # else hi = mid
    cmpq %rax, %rbx        # compare key with sorted[mid] (rbx - rax)
    jl .Lupdate_lo         # if rbx < rax, i.e., sorted[mid] < key

    # sorted[mid] >= key
    movq %r11, %r15        # hi = mid
    jmp .Linner_loop

    .Lupdate_lo:
    addq $1, %r11          # mid + 1
    movq %r11, %r12        # lo = mid + 1
    jmp .Linner_loop

    .Linner_end:
    # Result is in %r12 (lo)
    movq %r12, (%r8, %rdi, 8)  # idx[i] = lo

    incq %rdi              # i++
    jmp .Louter_loop

    .Lend:
    popq %r15
    popq %r14
    popq %r12
    ret

    .section .note.GNU-stack,"",@progbits
