    .text
    .globl lower_bound
    .type lower_bound, @function
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq %rbx
    testq %rdx, %rdx
    jle .Ldone
    xorl %r9d, %r9d            # t = 0
.Lkey_loop:
    movq (%rcx,%r9,8), %r10    # key
    xorl %r11d, %r11d          # lo = 0
    movq %rdi, %rax            # hi = n
.Lsearch:
    cmpq %rax, %r11
    jge .Lfound                # lo >= hi
    leaq (%r11,%rax), %rbx
    shrq $1, %rbx              # mid = (lo+hi)/2
    cmpq %r10, (%rsi,%rbx,8)   # sorted[mid] - key
    jl .Lright
    movq %rbx, %rax            # hi = mid
    jmp .Lsearch
.Lright:
    leaq 1(%rbx), %r11         # lo = mid+1
    jmp .Lsearch
.Lfound:
    movq %r11, (%r8,%r9,8)
    incq %r9
    cmpq %rdx, %r9
    jl .Lkey_loop
.Ldone:
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
