    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    # Zero hist[0 .. nbins-1]
    xor %eax, %eax              # rax = b = 0
.Lclear_loop:
    cmp %rdx, %rax              # b - nbins
    jge .Lclear_done            # done when b >= nbins
    movq $0, (%rcx,%rax,8)      # hist[b] = 0
    inc %rax
    jmp .Lclear_loop
.Lclear_done:

    # Count occurrences
    xor %eax, %eax              # rax = i = 0
.Lcount_loop:
    cmp %rdi, %rax              # i - n
    jge .Ldone                  # done when i >= n
    mov (%rsi,%rax,8), %r8      # r8 = data[i]
    incq (%rcx,%r8,8)           # hist[data[i]]++
    inc %rax
    jmp .Lcount_loop
.Ldone:

    ret
    .size histogram, .-histogram
