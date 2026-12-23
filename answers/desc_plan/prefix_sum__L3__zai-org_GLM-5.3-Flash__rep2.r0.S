# void prefix_sum(long n, const long *a, long *out)
# x86-64 System V, GNU assembler, AT&T syntax.
# AVX2 vectorized prefix sum, 8 elements per iteration (two 4-lane blocks),
# scalar tail for the remaining 0..7 elements.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     %rdi, %rcx              # rcx = n
    and     $-8, %rcx               # rcx = n & ~7  (elements for vector loop)
    shl     $3, %rcx                # rcx = byte count for vector part
    mov     %rdi, %r9               # r9 = n
    shl     $3, %r9                 # r9 = n * 8 (byte bound for scalar tail)

    xor     %eax, %eax              # rax = byte offset (0)
    xor     %r8d, %r8d              # r8 = running carry (0)
    vxorps  %ymm4, %ymm4, %ymm4     # ymm4 = zero (for blend-to-zero)

    test    %rcx, %rcx
    je      .Ltail

.Lvec_loop:
    # load a[i..i+3] and a[i+4..i+7]
    vmovdqu (%rsi,%rax), %ymm0
    vmovdqu 32(%rsi,%rax), %ymm2

    # broadcast carry into all qword lanes and add it to both blocks
    vmovq   %r8, %xmm1
    vpbroadcastq %xmm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm2, %ymm2

    # --- prefix sum of ymm0 (4 qword lanes), shift-by-1 step ---
    # ymm3 = copy of ymm0 shifted up by one qword lane
    # (lane0 = src lane3 will be blended to zero, lane1..3 = src lane0..2)
    vpermq  $0x93, %ymm0, %ymm3
    vpblendd $0xFC, %ymm3, %ymm4, %ymm3   # zero dword lanes 0..1 (qword lane 0)
    vpaddq  %ymm3, %ymm0, %ymm0

    # --- shift-by-2 step ---
    # ymm3 = copy of ymm0 with lanes 0,1 = src lane0, lanes 2,3 = src lane1
    vpermq  $0x44, %ymm0, %ymm3
    vpblendd $0xF0, %ymm3, %ymm4, %ymm3   # zero dword lanes 0..3 (qword lanes 0,1)
    vpaddq  %ymm3, %ymm0, %ymm0
    # now ymm0 lane j = a[i] + ... + a[i+j] + carry

    # --- prefix sum of ymm2 (a[i+4..i+7]), same two steps ---
    vpermq  $0x93, %ymm2, %ymm3
    vpblendd $0xFC, %ymm3, %ymm4, %ymm3
    vpaddq  %ymm3, %ymm2, %ymm2
    vpermq  $0x44, %ymm2, %ymm3
    vpblendd $0xF0, %ymm3, %ymm4, %ymm3
    vpaddq  %ymm3, %ymm2, %ymm2

    # --- cross add: block 2 must also include total of block 1 ---
    vpermq  $0xFF, %ymm0, %ymm3           # broadcast lane 3 of ymm0
    vpaddq  %ymm3, %ymm2, %ymm2

    # store both blocks
    vmovdqu %ymm0, (%rdx,%rax)
    vmovdqu %ymm2, 32(%rdx,%rax)

    # new carry = last element of block 2 (lane 3 of ymm2)
    vextracti128 $1, %ymm2, %xmm2
    vmovq   %xmm2, %r8

    add     $64, %rax                     # advance 8 elements
    cmp     %rcx, %rax
    jb      .Lvec_loop

.Ltail:
    cmp     %r9, %rax                     # rax < n*8 ?
    jae     .Ldone
    mov     (%rsi,%rax), %r10
    add     %r8, %r10
    mov     %r10, %r8
    mov     %r10, (%rdx,%rax)
    add     $8, %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
