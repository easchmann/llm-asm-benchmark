        .text
        .globl  histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi=n, rsi=data, rdx=nbins, rcx=hist

histogram:
        # save arguments that we need across the zeroing of hist
        movq    %rdi, %r8       # n
        movq    %rsi, %r9       # data
        movq    %rcx, %r10      # hist

        # zero the hist array
        movq    %r10, %rdi      # destination = hist
        xorl    %eax, %eax      # zero fill value
        movq    %rdx, %rcx      # count = nbins
        rep stosq               # write nbins zero qwords

        # main counting loop
        xorl    %edi, %edi      # i = 0
.Lloop:
        cmpq    %r8, %rdi       # i >= n ?
        jge     .Ldone

        movq    (%r9,%rdi,8), %rax   # load data[i]
        incq    (%r10,%rax,8)         # ++hist[data[i]]

        incq    %rdi
        jmp     .Lloop

.Ldone:
        ret
