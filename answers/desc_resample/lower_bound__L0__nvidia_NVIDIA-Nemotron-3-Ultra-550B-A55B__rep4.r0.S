.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq %rdx, %rdx
    jz .Ldone
.Louter:
    movq (%rcx), %r9          # load current key
    # binary search for lower bound
    xorq %rax, %rax           # lo = 0
    movq %rdi, %r10           # hi = n
.Lbin_loop:
    cmpq %rax, %r10
    jge .Lbin_done            # if lo >= hi, done
    movq %r10, %r11
    subq %rax, %r11
    shrq $1, %r11
    addq %rax, %r11           # r11 = mid = lo + (hi - lo)/2
    cmpq (%rsi,%r11,8), %r9   # compare sorted[mid] with key
    jl .Lless                 # if sorted[mid] < key
    # else hi = mid
    movq %r11, %r10
    jmp .Lbin_loop
.Lless:
    leaq 1(%r11), %rax        # lo = mid + 1
    jmp .Lbin_loop
.Lbin_done:
    movq %rax, (%r8)          # store result index
    addq $8, %rcx             # advance keys pointer
    addq $8, %r8              # advance idx pointer
    decq %rdx
    jnz .Louther
.Ldone:
    ret
.size lower_bound, .-lower_bound
