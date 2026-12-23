.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Clear hist array
    xor     %r8, %r8                # i = 0
.Lclear_loop:
    movq    $0, (%rcx,%r8,8)        # hist[i] = 0
    inc     %r8
    cmp     %rdx, %r8
    jl      .Lclear_loop

    # Main counting loop
    xor     %r9, %r9                # i = 0
.Lcount_loop:
    cmp     %rdi, %r9
    jge     .Ldone

    movq    (%rsi,%r9,8), %rax      # load data[i]
    incq    (%rcx,%rax,8)           # hist[data[i]]++

    inc     %r9
    jmp     .Lcount_loop

.Ldone:
    ret
