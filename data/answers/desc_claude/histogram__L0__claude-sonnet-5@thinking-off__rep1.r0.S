# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.type histogram,@function

histogram:
    # Zero out hist[0..nbins-1]
    xor     %rax, %rax
    mov     %rdx, %r8          # r8 = nbins (loop counter for zeroing)
    mov     %rcx, %r9          # r9 = hist pointer (save for later use)

zero_loop:
    test    %r8, %r8
    jz      zero_done
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r8
    jmp     zero_loop

zero_done:
    # Now accumulate: for i in [0, n): hist[data[i]]++
    xor     %r10, %r10         # r10 = i = 0

count_loop:
    cmp     %r10, %rdi
    jle     count_done
    mov     (%rsi, %r10, 8), %rax   # rax = data[i]
    incq    (%rcx, %rax, 8)        # hist[data[i]]++
    inc     %r10
    jmp     count_loop

count_done:
    ret
