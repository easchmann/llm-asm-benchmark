# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
# Zeros hist[0..nbins-1], then for i in [0,n): hist[data[i]]++.
# Data values are guaranteed in [0, nbins-1]; no bounds checks needed.
# Arrays do not overlap.

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    push    %rbx                    # callee-saved, used as hist base for pass B

    # ------------------------------------------------------------
    # Phase A: zero hist (nbins * 8 bytes at rcx)
    # rbx <- original hist pointer for the counting phase
    # ------------------------------------------------------------
    mov     %rcx, %rbx              # save hist base
    xor     %eax, %eax              # rax = 0 for the scalar tail store
    vpxor   %xmm0, %xmm0, %xmm0     # zero vector for 32-byte stores

.Lzero32:
    cmp     $4, %rdx                # at least 4 longs (32 bytes) left?
    jb      .Lzero_tail
    vmovups %ymm0, (%rcx)           # unaligned 32-byte zero store
    add     $32, %rcx
    sub     $4, %rdx
    jmp     .Lzero32

.Lzero_tail:
    cmp     $2, %rdx                # at least 2 longs (16 bytes) left?
    jb      .Lzero_one
    vmovups %xmm0, (%rcx)           # unaligned 16-byte zero store
    add     $16, %rcx
    sub     $2, %rdx

.Lzero_one:
    test    %rdx, %rdx              # one odd long left?
    jz      .Lcount_prep
    mov     %rax, (%rcx)            # 8-byte zero store

    # ------------------------------------------------------------
    # Phase B: counting pass, scalar (hist[data[i]]++)
    # rdi = n, rsi = data, rbx = hist
    # ------------------------------------------------------------
.Lcount_prep:
    mov     %rdi, %r9
    shr     $2, %r9                 # number of 4-element blocks
    jz      .Lrem_setup

    # 4-way pointer-unrolled scalar loop; increments commute, so
    # processing a block of 4 at once is semantically identical
    # to the sequential loop.
.Lloop4:
    mov     (%rsi), %rax
    incq    (%rbx,%rax,8)
    mov     8(%rsi), %rax
    incq    (%rbx,%rax,8)
    mov     16(%rsi), %rax
    incq    (%rbx,%rax,8)
    mov     24(%rsi), %rax
    incq    (%rbx,%rax,8)
    add     $32, %rsi
    dec     %r9
    jnz     .Lloop4

.Lrem_setup:
    and     $3, %rdi                # n mod 4 elements remain
    jz      .Ldone

.Lloop1:
    mov     (%rsi), %rax
    incq    (%rbx,%rax,8)
    add     $8, %rsi
    dec     %rdi
    jnz     .Lloop1

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalties
    pop     %rbx
    ret

    .size   histogram, .-histogram
