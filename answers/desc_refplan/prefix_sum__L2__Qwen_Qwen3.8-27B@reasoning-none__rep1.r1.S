# prefix_sum: compute inclusive prefix sum of a into out
# void prefix_sum(long n, const long *a, long *out)
# System V ABI: n in rdi, a in rsi, out in rdx

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # rax = running sum
    # rcx = index i
    # We'll use a simple loop

    xorq    rax, rax          # rax = 0 (running sum)
    xorq    rcx, rcx          # rcx = 0 (index)

.loop:
    # load a[i]
    # r8 = i * 8
    movq    $8, r8
    imulq   r8, rcx           # r8 = i * 8
    addq    rsi, r8           # r8 = a + i*8
    movq    (r8), r8          # r8 = a[i]

    # rax = rax + a[i]
    addq    r8, rax

    # store to out[i]
    movq    $8, r8
    imulq   r8, rcx           # r8 = i * 8
    addq    rdx, r8           # r8 = out + i*8
    movq    rax, (r8)

    # increment index
    incq    rcx

    # compare i with n
    cmpq    rdi, rcx
    jlq     .loop             # if i < n, continue

    ret

    .size prefix_sum, .-prefix_sum
