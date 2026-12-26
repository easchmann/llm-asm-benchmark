.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %r12
    pushq %r13
    movq %rdi, %r10          # n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx
    testq %rdx, %rdx
    jz .Lend

.Louter:
    movq (%rcx), %r12        # load key
    addq $8, %rcx            # advance keys pointer

    xorq %r9, %r9            # lo = 0
    movq %r10, %r11          # hi = n

.Lbinary:
    cmpq %r11, %r9           # compare lo and hi
    jae .Lbin_end            # if lo >= hi, exit
    movq %r9, %rax
    addq %r11, %rax
    shrq $1, %rax            # mid = (lo + hi) / 2
    movq (%rsi,%rax,8), %r13 # sorted[mid]
    cmpq %r12, %r13
    jl .Lless                # if sorted[mid] < key
    # else hi = mid
    movq %rax, %r11
    jmp .Lbinary
.Lless:
    # lo = mid + 1
    leaq 1(%rax), %r9
    jmp .Lbinary

.Lbin_end:
    movq %r9, (%r8)          # store idx
    addq $8, %r8             # advance idx pointer

    decq %rdx
    jnz .Louter

.Lend:
    popq %r13
    popq %r12
    ret
.size lower_bound, .-lower_bound
