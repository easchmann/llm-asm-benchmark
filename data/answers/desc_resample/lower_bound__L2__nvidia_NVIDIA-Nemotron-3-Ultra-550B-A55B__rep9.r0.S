.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %r12
    pushq %r13
    pushq %r14
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    .cfi_offset %r13, -16
    .cfi_offset %r14, -8

    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    xorq %r12, %r12          # t = 0
    movq %rdi, %rax          # high = n (rax)
    testq %rdx, %rdx
    jz .Ldone                # q == 0 (though q >= 1 per problem)

.Lloop_query:
    movq (%rcx,%r12,8), %r13 # key = keys[t]
    xorq %r14, %r14          # low = 0

.Lbsearch:
    cmpq %r14, %rax
    jge .Lstore_idx          # if low >= high, done
    leaq (%r14,%rax), %r10   # mid = low + high
    shrq %r10                # mid /= 2
    movq (%rsi,%r10,8), %r11 # val = sorted[mid]
    cmpq %r13, %r11          # compare val with key
    leaq 1(%r10), %r9        # mid + 1
    cmovlq %r9, %r14         # if val < key, low = mid + 1
    cmovgeq %r10, %rax       # else high = mid
    jmp .Lbsearch

.Lstore_idx:
    movq %r14, (%r8,%r12,8)  # idx[t] = low
    incq %r12
    cmpq %r12, %rdx
    jne .Lloop_query

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    ret
.size lower_bound, .-lower_bound
