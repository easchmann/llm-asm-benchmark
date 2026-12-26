# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Computes:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++)     hist[data[i]]++;

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    # Save callee-saved registers we use.
    push    %rbx
    push    %r12
    push    %r13

    # Keep the counting-loop inputs across the zeroing pass.
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = data (walking pointer)
    mov     %rcx, %rbx          # rbx = hist (kept, rcx walks)

    # ------------------------------------------------------------------
    # Zeroing pass: hist[0 .. nbins-1] = 0
    # ------------------------------------------------------------------
    pxor    %xmm0, %xmm0        # xmm0 = 0 (SSE2)

    mov     %rdx, %rax
    shl     $3, %rax            # rax = nbins * 8 = total bytes (multiple of 8)

    # First flush 16-byte chunks with movdqu while >= 16 bytes remain.
.Lzero16:
    cmp     $16, %rax
    jb      .Lzero8
    movdqu  %xmm0, (%rcx)
    add     $16, %rcx
    sub     $16, %rax
    jmp     .Lzero16

    # Then flush the remaining bytes (always a multiple of 8) with 8-byte stores.
.Lzero8:
    test    %rax, %rax
    jz      .Lzeroed
    movq    %xmm0, (%rcx)       # low 64 bits of xmm0 are zero
    add     $8, %rcx
    sub     $8, %rax
    jmp     .Lzero8

.Lzeroed:
    # ------------------------------------------------------------------
    # Counting pass:
    #   for (i = 0; i < n; i++) hist[data[i]]++;
    #
    # The scatter increment cannot be vectorized without AVX-512 scatter
    # (prohibited), so this loop is scalar. It is simple, dependency-light
    # and bounded by the store-to-increment round trip of local memory.
    # ------------------------------------------------------------------
    mov     %r12, %rdi          # rdi = loop counter (n down to 0)
    mov     %rbx, %rcx          # rcx = hist base
    test    %rdi, %rdi
    jz      .Ldone

.Lcount:
    mov     (%r13), %rax        # rax = data[i] (guaranteed 0 <= rax < nbins)
    add     $8, %r13            # advance data pointer
    incq    (%rcx,%rax,8)       # hist[data[i]]++
    dec     %rdi
    jnz     .Lcount

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
