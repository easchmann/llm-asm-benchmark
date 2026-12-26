    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V: rdi=n, rsi=data, rdx=nbins, rcx=hist
    xor %eax, %eax          # eax = 0 (bin index)
.Lclear_loop:
    cmp %rdx, %rax          # if eax >= nbins, done clearing
    jge .Lcount_start
    movq $0, (%rcx,%rax,8)  # hist[eax] = 0
    inc %rax
    jmp .Lclear_loop

.Lcount_start:
    xor %rax, %rax          # eax = 0 (data index)
.Lcount_loop:
    cmp %rdi, %rax          # if eax >= n, done counting
    jge .Ldone
    movq (%rsi,%rax,8), %r8 # r8 = data[rax]
    incq (%rcx,%r8,8)       # hist[r8]++
    inc %rax
    jmp .Lcount_loop

.Ldone:
    ret
    .size histogram, .-histogram
