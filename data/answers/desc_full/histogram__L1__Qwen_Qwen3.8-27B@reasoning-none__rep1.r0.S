    .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save arguments
    mov     r12, rdx          # r12 = nbins
    mov     r13, rcx          # r13 = hist
    mov     r14, rsi          # r14 = data
    mov     r15, rdi          # r15 = n

    # Zero out hist[0..nbins-1]
    mov     rdi, r13          # rdi = hist
    mov     rcx, r12          # rcx = nbins
    xor     rax, rax          # rax = 0
    rep stosq

    # Now rdi = hist + 8*nbins, rcx = 0
    # r12 = nbins, r13 = hist, r14 = data, r15 = n

    # Check if n == 0
    test    r15, r15
    jz      .done

    # Loop over data elements
    .loop:
        mov     rax, [r14]    # rax = data[i] (index)
        add     r14, 8        # advance data pointer
        dec     r15           # decrement count

        # hist[rax] += 1
        # r13 = hist base pointer
        # rax = index (0 to nbins-1)
        # Address: r13 + rax*8
        mov     rbx, [r13 + rax*8]
        add     rbx, 1
        mov     [r13 + rax*8], rbx

        test    r15, r15
        jnz     .loop

.done:
    ret
