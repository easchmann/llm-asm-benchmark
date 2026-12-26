/* lower_bound: for each key, find index of first element >= key in sorted array */
.text
.globl lower_bound
lower_bound:
    pushq %r12
    pushq %r13
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r9           # q
    testq %r9, %r9
    je   .Ldone              # if q == 0 (not expected) return

.Louter:
    movq (%rcx), %rdi        # key = *keys
    xorl %eax, %eax          # low = 0
    movq %r12, %r11          # high = n

    # While low < high
    cmpq %r11, %rax
    jae  .Lstore

.Lbinloop:
    # mid = low + (high - low) / 2
    movq %r11, %rdx
    subq %rax, %rdx
    shrq %rdx
    addq %rax, %rdx

    movq (%r13,%rdx,8), %r10 # load sorted[mid]
    cmpq %rdi, %r10
    jl   .Lless
    movq %rdx, %r11          # high = mid
    jmp  .Lcheck
.Lless:
    leaq 1(%rdx), %rax       # low = mid + 1
.Lcheck:
    cmpq %r11, %rax
    jb   .Lbinloop

.Lstore:
    movq %rax, (%r8)         # *idx = low
    addq $8, %rcx            # keys++
    addq $8, %r8             # idx++
    decq %r9
    jnz  .Louter

.Ldone:
    popq %r13
    popq %r12
    ret
