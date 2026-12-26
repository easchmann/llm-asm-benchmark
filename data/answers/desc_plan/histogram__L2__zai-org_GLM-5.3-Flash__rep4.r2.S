# void histogram(long n, const long *data, long nbins, long *hist)
# System V: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Algorithm (plan, with one fix): zero hist first, then for each bin b
# scan all of data with AVX2: vpcmpeqq against a broadcast of b, and
# accumulate the compare masks with vpaddq (each match adds 0xFFFF...,
# i.e. -1, per lane).  FIX vs. plan: the plan's vpsadbw reduction is wrong,
# because a matching qword is eight 0xFF bytes and vpsadbw sums unsigned
# byte differences, giving 8*255 per match, not 8.  Accumulating the masks
# directly gives -count per lane, which a single vpsubq from zero converts
# to the count at the end of each bin pass.  Scalar tail (n mod 4
# elements) is counted in r9 and folded into lane 0's total.  Each hist
# entry is written exactly once, at the end of its bin pass; per-bin pass
# stores hist[b..b+3], which is always inside hist since b <= nbins-1
# only reaches +24 when nbins-b >= 4.

    .text
    .p2align 4
    .globl histogram
histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r13              # r13 = n
    mov %rsi, %rbx              # rbx = data base
    mov %rdx, %r14              # r14 = nbins
    mov %rcx, %r12              # r12 = hist base

    vpxor %ymm15, %ymm15, %ymm15    # ymm15 = all-zero vector

# -------------------------------------------------------------------
# Zero-fill hist (nbins qwords).  hist is only guaranteed 8-byte
# aligned, so use unaligned 32-byte stores plus a qword tail loop.
# -------------------------------------------------------------------
    lea (%r12,%r14,8), %r10     # r10 = one-past-the-end byte pointer
    mov %r12, %r11              # r11 = running fill pointer
.Lzf:
    mov %r10, %rax
    sub %r11, %rax              # bytes remaining
    cmp $32, %rax
    jl .Lzf_tail
    vmovdqu %ymm15, (%r11)      # zero 32 bytes (unaligned store)
    add $32, %r11
    jmp .Lzf
.Lzf_tail:
    cmp %r10, %r11
    jae .Lzf_done
    movq $0, (%r11)             # zero the remaining 1..3 qwords
    add $8, %r11
    jmp .Lzf_tail
.Lzf_done:

# -------------------------------------------------------------------
# Outer loop: one pass over data per bin b = r15.
# -------------------------------------------------------------------
    xor %r15d, %r15d            # b = 0
.Lbin:
    xor %r9d, %r9d              # r9 = scalar-tail match count
    vpxor %ymm3, %ymm3, %ymm3   # ymm3 = per-lane mask accumulator
    movq %r15, %xmm0
    vpbroadcastq %xmm0, %ymm0   # ymm0 = broadcast of b
    mov %rbx, %rsi              # rsi = running data pointer
    mov %r13, %rcx
    shr $2, %rcx                # rcx = n / 4 full blocks
    mov %r13, %rdx
    and $3, %rdx                # rdx = n & 3 tail elements

.Lvec:
    test %rcx, %rcx
    jz .Ltail
    vmovdqu (%rsi), %ymm1       # four longs (8-byte-aligned, unaligned OK)
    add $32, %rsi
    vpcmpeqq %ymm1, %ymm0, %ymm2    # all-ones per matching qword (= -1)
    vpaddq %ymm2, %ymm3, %ymm3  # lane sum: -(matches) after all blocks
    dec %rcx
    jnz .Lvec

.Ltail:
    test %rdx, %rdx
    jz .Lendpass
.Ltail_loop:
    cmp (%rsi), %r15            # data element == b ?
    jne .Lskip
    inc %r9
.Lskip:
    add $8, %rsi
    dec %rdx
    jnz .Ltail_loop

.Lendpass:
    vpsubq %ymm3, %ymm15, %ymm3     # negate: each lane = match count / lane
    vextracti128 $1, %ymm3, %xmm2   # xmm2 = lanes 2,3
    vmovq %xmm3, %rax               # lane 0
    vpextrq $1, %xmm3, %r8          # lane 1
    vmovq %xmm2, %rcx               # lane 2
    vpextrq $1, %xmm2, %r10         # lane 3
    add %r9, %rax                   # fold scalar-tail count into lane 0
    lea (%r12,%r15,8), %r11         # &hist[b]
    mov %rax, (%r11)
    mov %r8, 8(%r11)
    mov %rcx, 16(%r11)
    mov %r10, 24(%r11)
    inc %r15
    cmp %r14, %r15
    jb .Lbin

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
