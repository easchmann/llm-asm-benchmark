.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # Turn rdx into an end-pointer for the keys array (keys + q*8)
    leaq (%rcx,%rdx,8), %rdx

.Lloop_keys:
    cmpq %rdx, %rcx
    jge  .Ldone

    movq (%rcx), %r10        # key = *keys_ptr
    xorq %r11, %r11          # lo = 0
    movq %rdi, %rax          # hi = n

.Lbsearch:
    cmpq %r11, %rax
    jle  .Lstore

    movq %r11, %r9
    addq %rax, %r9
    shrq $1, %r9              # mid = (lo + hi) / 2

    cmpq %r10, (%rsi,%r9,8)   # flags = sorted[mid] - key
    jl   .Lgo_right           # sorted[mid] < key -> search right half

    movq %r9, %rax            # hi = mid
    jmp  .Lbsearch

.Lgo_right:
    leaq 1(%r9), %r11          # lo = mid + 1
    jmp  .Lbsearch

.Lstore:
    movq %r11, (%r8)          # *idx_ptr = lo
    addq $8, %rcx              # keys_ptr++
    addq $8, %r8               # idx_ptr++
    jmp  .Lloop_keys

.Ldone:
    ret
.size lower_bound, .-lower_bound
