# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.type histogram, @function

histogram:
    # First, zero out hist[0..nbins-1]
    xor     %rax, %rax
    mov     %rdx, %r8          # r8 = nbins (save for zeroing loop)
    mov     %rcx, %r9          # r9 = hist pointer (save)

zero_loop:
    cmp     %r8, %rax
    jge     zero_done
    movq    $0, (%r9,%rax,8)
    inc     %rax
    jmp     zero_loop

zero_done:
    # Now do the histogram counting
    # rdi = n, rsi = data, r9 = hist
    xor     %rax, %rax         # rax = i = 0

count_loop:
    cmp     %rdi, %rax
    jge     count_done
    mov     (%rsi,%rax,8), %rcx   # rcx = data[i]
    incq    (%r9,%rcx,8)          # hist[data[i]]++
    inc     %rax
    jmp     count_loop

count_done:
    ret

.size histogram, .-histogram
