# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi=n, rsi=data, rdx=nbins, rcx=hist
#
# Zero-fills hist[0..nbins-1] (with AVX, unaligned stores), then counts
# each data element with a scalar read-modify-write into hist[v].
# Only rbx is callee-saved and needs preservation.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # Save rbx, stash the pointers/counts while args are still in place.
    push   %rbx
    mov    %rcx, %rbx              # rbx = hist base (kept for whole function)
    mov    %rsi, %r10              # r10 = stash of data pointer

    # ---- Phase A: zero-fill hist[0..nbins-1] ------------------------------
    # rdx = nbins is consumed as the countdown; rcx is the store pointer.
    vpxor  %ymm0, %ymm0, %ymm0     # ymm0 = 0 (32 bytes = 4 longs)
    mov    %rbx, %rcx              # rcx = hist
.Lzero_vec:
    cmp    $4, %rdx
    jl     .Lzero_tail
    vmovdqu %ymm0, (%rcx)          # store 4 zeroed longs (unaligned OK)
    add    $32, %rcx
    sub    $4, %rdx
    jmp    .Lzero_vec
.Lzero_tail:
    # 0..3 longs left: plain qword stores
    test   %rdx, %rdx
    jz     .Lcount
.Lzero_q:
    movq   $0, (%rcx)
    add    $8, %rcx
    dec    %rdx
    jnz    .Lzero_q

    # ---- Phase B: counting loop (scalar) ----------------------------------
.Lcount:
    mov    %r10, %rsi              # rsi = data pointer
    xor    %rax, %rax              # (clear high garbage; rax reloaded below)
.Lcount_loop:
    mov    (%rsi), %rax            # rax = data[i] = v (guaranteed 0..nbins-1)
    addq   $1, (%rbx,%rax,8)       # hist[v]++
    add    $8, %rsi                # next element
    dec    %rdi                    # countdown n .. 0 (n >= 1 guaranteed)
    jnz    .Lcount_loop

    pop    %rbx
    ret
    .size  histogram, .-histogram
