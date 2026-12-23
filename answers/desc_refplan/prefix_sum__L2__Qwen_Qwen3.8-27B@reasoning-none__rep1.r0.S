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

    xor     rax, rax          # rax = 0 (running sum)
    xor     rcx, rcx          # rcx = 0 (index)

.loop:
    # load a[i]
    mov     r8, 8
    imul    r8, rcx           # r8 = i * 8
    add     r8, rsi           # r8 = a + i*8
    mov     r8, [r8]         # r8 = a[i]

    # rax = rax + a[i]
    add     rax, r8

    # store to out[i]
    mov     r8, 8
    imul    r8, rcx           # r8 = i * 8
    add     r8, rdx           # r8 = out + i*8
    mov     [r8], rax

    # increment index
    inc     rcx

    # compare i with n
    cmp     rcx, rdi
    jl      .loop             # if i < n, continue

    ret

    .size prefix_sum, .-prefix_sum
