# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
# Uses only caller-saved registers.

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # --- Loop 1: clear hist[0 .. nbins-1] ---
    xor     %eax, %eax              # b = 0
.Lclear:
    cmp     %rdx, %rax
    jge     .Lclear_done            # while b < nbins
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0
    inc     %rax
    jmp     .Lclear
.Lclear_done:

    # --- Loop 2: count occurrences ---
    xor     %eax, %eax              # i = 0
.Lcount:
    cmp     %rdi, %rax
    jge     .Ldone                  # while i < n
    mov     (%rsi,%rax,8), %r8      # r8 = data[i]
    incq    (%rcx,%r8,8)            # hist[r8]++
    inc     %rax
    jmp     .Lcount

.Ldone:
    ret

    .size histogram, .-histogram
