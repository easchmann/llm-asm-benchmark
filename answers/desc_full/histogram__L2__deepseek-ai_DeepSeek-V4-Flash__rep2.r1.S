        .globl histogram
        .text

histogram:
        # rdi = n, rsi = data, rdx = nbins, rcx = hist
        # Zero out hist array
        xor     %eax, %eax
        mov     %rdx, %r8        # r8 = nbins
        shl     $3, %r8          # r8 = nbins * 8 (bytes)
        xor     %r9, %r9
.Lzero:
        mov     %rax, (%rcx, %r9, 8)
        inc     %r9
        cmp     %rdx, %r9
        jb      .Lzero

        # Main histogram loop
        xor     %r10, %r10       # i = 0
.Lloop:
        cmp     %rdi, %r10
        jae     .Ldone

        mov     (%rsi, %r10, 8), %rax   # data[i]
        # Verify bounds (defensive, not strictly needed but safe)
        cmp     %rdx, %rax
        jae     .Lskip
        incq    (%rcx, %rax, 8)
.Lskip:
        inc     %r10
        jmp     .Lloop

.Ldone:
        ret
