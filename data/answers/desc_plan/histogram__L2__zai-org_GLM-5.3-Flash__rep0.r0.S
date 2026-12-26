# void histogram(long n, const long *data, long nbins, long *hist)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# Uses AVX2 instructions (vpxor / vmovdqu); no AVX-512.
# hist is output only (initial contents undefined) and must be zeroed here.
# Every data[i] is guaranteed to be in [0, nbins-1], so no bounds check is
# needed when incrementing buckets.

    .text
    .globl  histogram
    .type   histogram, @function

# Register assignment:
#   rdi = n                     (argument, consumed during setup)
#   rsi = data                  (argument, consumed during setup)
#   rdx = nbins                 (argument, consumed as element counter in zero phase)
#   rcx = hist                  (argument, consumed during setup)
#   r13 = hist base pointer     (callee-saved, kept across all phases)
#   r12 = running data pointer  (callee-saved)
#   rbx = one-past-end of data  (callee-saved)
#   rax / r8 = scratch

histogram:
    # Prologue: 3 pushes on an entry rsp ≡ 8 (mod 16) leaves rsp 16-byte
    # aligned; harmless since we make no calls.
    push    %rbx
    push    %r12
    push    %r13

    mov     %rcx, %r13          # r13 = hist
    mov     %rsi, %r12          # r12 = data (running pointer)
    lea     (%rsi,%rdi,8), %rbx # rbx = data + n*8  (one-past-end)

    # ----------------------------------------------------------------
    # Phase B: zero-initialize hist (nbins qwords).
    # ----------------------------------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0 # zero the full ymm0 (VEX encoding)
    mov     %r13, %r8           # r8 = current store address
    mov     %rdx, %r9           # r9 = remaining element count (nbins)

.Lzero_vec:
    cmp     $4, %r9
    jl      .Lzero_tail
    vmovdqu %ymm0, (%r8)        # 4 unaligned qword stores per iteration
    add     $32, %r8
    sub     $4, %r9
    jmp     .Lzero_vec

.Lzero_tail:
    xor     %eax, %eax          # rax = 0 for scalar qword stores
.Lzero_tail_loop:
    test    %r9, %r9
    jz      .Lcount
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %r9
    jmp     .Lzero_tail_loop

    # ----------------------------------------------------------------
    # Phase C: counting loop (scalar).
    # Vectorizing the increments does not pay off: AVX2 has no integer
    # scatter, so each loaded bucket index would need extract + separate
    # increment anyway, which is no better than a plain scalar load.
    # ----------------------------------------------------------------
.Lcount:
    cmp     %rbx, %r12          # data walked +8 bytes per iteration;
    je      .Ldone              # exactly n iterations, n >= 1 guaranteed.
    mov     (%r12), %rax        # rax = data[i] (bucket index b)
    add     $8, %r12
    incq    (%r13,%rax,8)       # hist[b]++ : qword increment, never wraps
                                # (count <= n <= 2^63); a dword increment
                                # would truncate and must NOT be used.
    jmp     .Lcount

.Ldone:
    vzeroupper              # clear dirty upper ymm halves for legacy-SSE callers
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   histogram, .-histogram
