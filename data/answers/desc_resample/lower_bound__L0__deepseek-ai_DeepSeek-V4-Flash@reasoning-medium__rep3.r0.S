    .text
    .globl lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
lower_bound:
    pushq %r12              # save callee-saved register
    movq %rdi, %r12         # r12 = n
    movq %rdx, %r11         # r11 = q (loop counter)
    movq %rcx, %r9          # r9 = keys pointer
    movq %r8, %r10          # r10 = idx pointer
    # rsi = sorted base (already there)

    testq %r11, %r11
    je .Ldone               # if q == 0 (not expected, but safe)

.Louter:                    # for each key
    xorl %ecx, %ecx         # lo = 0
    movq %r12, %rdi         # hi = n

.Linner:                    # binary search while lo < hi
    cmpq %rdi, %rcx
    jge .Linner_done

    # mid = lo + (hi - lo) / 2
    movq %rdi, %rax
    subq %rcx, %rax         # hi - lo
    sarq $1, %rax           # (hi - lo) / 2
    addq %rcx, %rax         # mid

    # compare sorted[mid] < keys[t]
    movq (%r9), %rdx        # key = keys[t]
    movq (%rsi,%rax,8), %r8 # sorted[mid]
    cmpq %rdx, %r8          # sorted[mid] - key
    jl .Lset_lo

    # if sorted[mid] >= key, hi = mid
    movq %rax, %rdi
    jmp .Linner

.Lset_lo:                   # if sorted[mid] < key, lo = mid + 1
    leaq 1(%rax), %rcx
    jmp .Linner

.Linner_done:
    movq %rcx, (%r10)       # idx[t] = lo
    addq $8, %r9            # advance keys pointer
    addq $8, %r10           # advance idx pointer
    decq %r11
    jnz .Louter

.Ldone:
    popq %r12
    ret
