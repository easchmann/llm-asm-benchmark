.section .text
.globl lower_bound
.type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each key in keys[0..q-1], find the first index i in sorted[0..n-1] such that sorted[i] >= key,
# or n if no such element exists. Store the index in idx.
lower_bound:
    push %r12                   # save callee-saved register (also aligns stack to 16 bytes)

    # Registers at entry (System V AMD64 ABI):
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    test %rdx, %rdx             # q >= 1 by contract, but handle q==0 gracefully
    jz 1f

outer_loop:
    mov %rdi, %rax              # hi = n
    xor %r11, %r11              # lo = 0
    mov (%rcx), %r10            # load current key

binary_loop:
    cmp %r11, %rax              # compare lo and hi
    jge binary_done             # if lo >= hi, search finished
    lea %r9, (%r11, %rax)       # mid = lo + hi
    shr $1, %r9                 # mid = (lo + hi) / 2 (unsigned shift, indices non-negative)
    mov %r12, (%rsi, %r9, 8)    # load sorted[mid] into r12
    cmp %r12, %r10              # compare sorted[mid] with key (signed)
    jl less_than                # if sorted[mid] < key
    mov %r9, %rax               # hi = mid
    jmp binary_loop
less_than:
    lea %r11, 1(%r9)            # lo = mid + 1
    jmp binary_loop

binary_done:
    mov %r11, (%r8)             # store result index
    add $8, %rcx                # advance keys pointer
    add $8, %r8                 # advance idx pointer
    dec %rdx                    # decrement remaining key count
    jnz outer_loop

1:
    pop %r12                    # restore callee-saved register
    ret
.size lower_bound, .-lower_bound
