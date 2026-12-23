# ---------------------------------------------------------------------------
#  void histogram(long n, const long *data, long nbins, long *hist);
#
#  System V ABI:  rdi = n, rsi = data, rdx = nbins, rcx = hist
#
#  hist[b] = number of i with data[i] == b,   0 <= b < nbins
#
#  No calls, no stack usage, no callee-saved registers touched.
# ---------------------------------------------------------------------------
        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function

histogram:
        # ---- degenerate case: one bin, every element lands in bin 0 ----
        # (data[i] = 0 for all i, so hist[0] = n)
        cmp     $1, %rdx
        jne     .Lgeneral
        mov     %rdi, (%rcx)
        ret

.Lgeneral:
        # ================= Phase 1: zero hist[0 .. nbins-1] ================
        # Use REP STOSQ (fast-strings path on all modern x86-64).
        # REP STOSQ destroys rdi, rcx, rax -> keep n and hist in r8 / r9.
        mov     %rdi, %r8               # r8  = n
        mov     %rcx, %r9               # r9  = hist (base, kept for phase 2)
        mov     %rdx, %rcx              # rcx = nbins  = REP counter
        xor     %eax, %eax              # rax = 0      = value to store
        mov     %r9, %rdi               # rdi = destination
        cld
        rep     stosq                   # hist[0..nbins-1] = 0

        # ================= Phase 2: count occurrences ======================
        lea     (%rsi,%r8,8), %r11      # r11 = data + n*8 (one past the end)
        cmp     $4, %r8
        jb      .Ltail                  # less than 4 elements -> scalar tail

        lea     -32(%r11), %rcx         # last legal start of a 4-element group
        .p2align 4

.Lloop4:
        # fetch 4 data values first so their loads run in parallel
        mov       (%rsi), %rax
        mov      8(%rsi), %rdx
        mov     16(%rsi), %r8
        mov     24(%rsi), %r10

        # then issue the 4 independent read-modify-writes
        incq      (%r9,%rax,8)
        incq      (%r9,%rdx,8)
        incq      (%r9,%r8,8)
        incq      (%r9,%r10,8)

        add     $32, %rsi               # 4 elements = 32 bytes
        cmp     %rcx, %rsi
        jbe     .Lloop4

        # ---- remainder: 0 .. 3 elements ----
.Ltail:
        cmp     %r11, %rsi
        jae     .Ldone
.Ltailloop:
        mov     (%rsi), %rax
        incq    (%r9,%rax,8)
        add     $8, %rsi
        cmp     %r11, %rsi
        jb      .Ltailloop

.Ldone:
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
