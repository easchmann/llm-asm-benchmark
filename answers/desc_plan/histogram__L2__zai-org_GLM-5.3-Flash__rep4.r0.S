# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Strategy (note on the plan): the plan intended to reduce compare masks with
# vpsadbw + a shift-by-3, but vpsadbw sums byte differences, so a matching
# all-ones qword contributes 2040 (= 8*255) per lane, not 8 -- shift-by-3
# would yield 255*count, not count. Fixed here instead: vpcmpeqq yields -1
# (0xFFFF...FF) per matching qword, so plain vpaddq accumulation gives
# -count per lane; a single vpsubq from zero at the end yields the count.
# Everything else follows the plan.

    .text
    .p2align 4
    .globl histogram
histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # entry rsp = 8 (mod 16); after five pushes rsp = 0 (mod 16): aligned.

    # Callee-saved copies of the arguments.
    mov %rdi, %r13              # r13 = n
    mov %rsi, %rbx              # rbx = data base (never changes)
    mov %rdx, %r14              # r14 = nbins (never changes)
    mov %rcx, %r12              # r12 = hist base (never changes)

    vpxor %ymm15, %ymm15, %ymm15    # ymm15 = zero vector (loop-invariant)

# -------------------------------------------------------------------
# Zero-fill hist (initial contents undefined; output-only).
# hist has nbins qwords; nbins is only guaranteed 8-byte aligned, so use
# unaligned 32-byte stores.
# -------------------------------------------------------------------
    mov %r12, %r10              # r10 = running fill pointer
    mov %r14, %rax              # rax = remaining qword count
.Lzf_vec:
    cmp $4, %rax
    jl .Lzf_tail
    vmovdqu %ymm15, (%r10)
    add $32, %r10
    sub $4, %rax
    jmp .Lzf_vec
.Lzf_tail:
    test %rax, %rax
    jz .Lzf_done
    movq $0, (%r10)
    add $8, %r10
    dec %rax
    jnz .Lzf_tail
.Lzf_done:

# -------------------------------------------------------------------
# Outer loop over bins: b = 0 .. nbins-1 (do-while; nbins >= 1).
# -------------------------------------------------------------------
    xor %r15d, %r15d            # r15 = b
.Lbin:
    xor %r9d, %r9d              # r9  = scalar tail match count
    vpxor %xmm3, %xmm3, %xmm3   # ymm3 = accumulator (VEX-128 zeroes upper)

    vmovq %xmm0, %r15
    vpbroadcastq %xmm0, %ymm0   # ymm0 = broadcast of b

    mov %rbx, %rsi              # rsi = running data pointer
    mov %r13, %rcx
    shr $2, %rcx                # rcx = n / 4  (full 4-element blocks)
    mov %r13, %rdx
    and $3, %rdx                # rdx = n % 4  (scalar tail elements)

# ----- inner vector loop: 4 longs per iteration -----
    test %rcx, %rcx
    jz .Ltail
.Lvec:
    vmovdqu (%rsi), %ymm1       # unaligned load of data[4i..4i+3]
    add $32, %rsi
    vpcmpeqq %ymm0, %ymm1, %ymm2    # lane = -1 if match, else 0
    vpaddq %ymm2, %ymm3, %ymm3      # accumulate (-count per lane)
    dec %rcx
    jnz .Lvec

# ----- scalar tail: n % 4 elements -----
.Ltail:
    test %rdx, %rdx
    jz .Lstore
.Ltailloop:
    cmpq %r15, (%rsi)           # data element == b ? (full 64-bit compare)
    jne .Lskip
    inc %r9
.Lskip:
    add $8, %rsi
    dec %rdx
    jnz .Ltailloop

# ----- end of bin pass: finish lanes and write hist[b..b+3] -----
.Lstore:
    vpsubq %ymm3, %ymm15, %ymm3     # 0 - (-count) = count per lane

    vextracti128 $1, %ymm3, %xmm2   # xmm2 = lanes 2,3
    vmovq  %rax, %xmm3              # lane 0
    vpextrq $1, %xmm3, %rdx         # lane 1
    vpextrq $0, %xmm2, %rcx         # lane 2
    vpextrq $1, %xmm2, %r8          # lane 3

    add %r9, %rax                   # fold scalar-tail matches into lane 0

    mov %rax,  (%r12,%r15,8)
    mov %rdx, 8(%r12,%r15,8)
    mov %rcx, 16(%r12,%r15,8)
    mov %r8,  24(%r12,%r15,8)

    inc %r15
    cmp %r14, %r15
    jne .Lbin

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
