# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # First pass: zero hist[0 .. nbins-1] using rep stosq
    mov     r9,  rdi            # save n
    mov     r8,  rcx            # save hist pointer
    mov     rdi, r8             # dest = hist
    mov     rcx, rdx            # count = nbins
    xor     eax, eax            # value to store (0)
    rep stosq                   # zero nbins longs; rdi -> past hist, rcx = 0

    # Save i = 0 in rcx for loop bookkeeping (rcx is dead here)
    xor     ecx, ecx

    # Second pass: count data[i] into hist[data[i]]
    # rsi walks data, r10 = one-past-the-end of data
    lea     r10, [rsi + r9*8]
.Lcount_loop:
    cmp     rsi, r10
    jae     .Ldone
    mov     rax, [rsi]          # rax = data[i]
    inc     qword ptr [r8 + rax*8]   # hist[data[i]]++
    add     rsi, 8
    inc     rcx                 # i++ (insignificant; loop ends via pointer)
    jmp     .Lcount_loop
.Ldone:
    ret
    .size histogram, .-histogram
