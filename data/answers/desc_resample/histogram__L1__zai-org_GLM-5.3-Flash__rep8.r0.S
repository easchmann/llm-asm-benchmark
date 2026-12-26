    .text
    .globl histogram
    .type  histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 args:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
histogram:
    # Preserve arguments in callee-saved-free registers before
    # rep stosq clobbers rdi/rcx.
    movq %rdi, %r8          # r8 = n (remaining count)
    movq %rsi, %r9          # r9 = data pointer
    movq %rcx, %r10         # r10 = hist pointer

    # ---- Zero hist[0 .. nbins-1] ----
    # rep stosq needs: rdi = destination, rcx = count, rax = fill value
    movq %r10, %rdi         # rdi = hist
    movq %rdx, %rcx         # rcx = nbins
    xorl %eax, %eax         # rax = 0
    rep stosq               # zero nbins quadwords at hist

    # ---- Counting loop ----
    testq %r8, %r8
    jz .Ldone               # n == 0 (defensive; n >= 1 per contract)

.Lloop:
    movq (%r9), %rax        # rax = data[i]  (guaranteed 0 <= data[i] <= nbins-1)
    addq $8, %r9            # advance data pointer
    incq (%r10,%rax,8)      # hist[data[i]]++
    decq %r8
    jnz .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
