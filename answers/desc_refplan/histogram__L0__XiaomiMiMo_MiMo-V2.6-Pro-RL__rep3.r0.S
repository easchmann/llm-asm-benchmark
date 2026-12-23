        .text
        .globl  histogram
        .type   histogram, @function
#
# void histogram(long n, const long *data, long nbins, long *hist)
#
#   %rdi = n      (>= 1)
#   %rsi = data   (n longs, each in [0, nbins-1])
#   %rdx = nbins  (>= 1)
#   %rcx = hist   (nbins longs, output only)
#
# Only caller-saved registers are used (%rax, %rdx, %rcx, %rdi, %rsi, %r8, %r9,
# %xmm0), so no register needs to be saved and no stack frame is created.
#
histogram:
        # ---- 1) hist[b] = 0 for b = 0 .. nbins-1 ---------------------------
        # Store 0 two elements at a time with SSE2 (movdqu has no alignment
        # requirement), then handle the possible odd tail element scalar-wise.
        pxor    %xmm0, %xmm0            # xmm0 = 128 bits of zero
        xorl    %eax, %eax              # b = 0
        movq    %rdx, %r9
        andq    $-2, %r9                # r9 = 2 * (nbins / 2)

.Lclear_vec:
        cmpq    %r9, %rax
        jge     .Lclear_tail
        movdqu  %xmm0, (%rcx,%rax,8)    # hist[b], hist[b+1] = 0
        addq    $2, %rax
        jmp     .Lclear_vec

.Lclear_tail:
        cmpq    %rdx, %rax
        jge     .Lclear_done
        movq    $0, (%rcx,%rax,8)       # hist[b] = 0
        incq    %rax
        jmp     .Lclear_tail

.Lclear_done:
        # ---- 2) hist[data[i]]++ for i = 0 .. n-1 ---------------------------
        # The addresses are data dependent, so this stays scalar:
        #   r8 = data[i]; ++hist[r8]
        xorl    %eax, %eax              # i = 0
        testq   %rdi, %rdi
        jle     .Ldone                  # n >= 1 normally, kept for safety

.Lcount_loop:
        movq    (%rsi,%rax,8), %r8      # r8 = data[i]
        incq    (%rcx,%r8,8)            # hist[r8]++
        incq    %rax                    # i++
        cmpq    %rdi, %rax
        jl      .Lcount_loop

.Ldone:
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
